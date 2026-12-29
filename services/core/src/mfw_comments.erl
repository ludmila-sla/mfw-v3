-module(mfw_comments).

-export([page/4, create/4, delete/2, like/2, unlike/2, forget/1, forget_chapter/1, moderate/1, forget_user/1]).

-define(COLLECTION, <<"comments">>).
-define(LIKES, <<"commentLikes">>).
-define(MAX_REPLIES, 50).
-define(PER_MINUTE, 20).

-spec page(mfw_auth:session(), binary(), binary(), cowboy_req:req()) -> map().
page(Session, Slug, ChapterId, Request) ->
    {Book, Blocks} = published(Session, Slug, ChapterId),
    Hidden = hidden(Session),
    Visible = #{<<"chapterId">> => ChapterId, <<"userId">> => #{<<"$nin">> => Hidden}},
    Anchored =
        case mfw_input:query(Request, <<"block">>, 64) of
            undefined -> Visible;
            Block -> Visible#{<<"blockId">> => Block}
        end,
    {Roots, Next} = mfw_page:run(?COLLECTION, Anchored#{<<"parentId">> => null}, <<"createdAt">>,
        Request),
    RootIds = [Id || #{<<"_id">> := Id} <- Roots],
    Replies = mfw_db:find(?COLLECTION, Visible#{<<"parentId">> => #{<<"$in">> => RootIds}},
        #{sort => {<<"createdAt">>, 1, <<"_id">>, 1}}),
    View = view(Session, Book, Blocks, Roots ++ Replies),
    Items = [(View(Root))#{replies => lists:sublist(
        [View(Reply) || #{<<"parentId">> := Parent} = Reply <- Replies, Parent =:= Id],
        ?MAX_REPLIES)} || #{<<"_id">> := Id} = Root <- Roots],
    All = mfw_db:find(?COLLECTION, Visible, #{projection => #{<<"blockId">> => 1}}),
    Counts = lists:foldl(fun
        (#{<<"blockId">> := Block}, Acc) -> maps:update_with(Block, fun(N) -> N + 1 end, 1, Acc);
        (_General, Acc) -> Acc
    end, #{}, All),
    #{items => Items, nextCursor => Next, blockCounts => Counts, total => length(All)}.

-spec create(mfw_auth:session(), binary(), binary(), map()) -> map().
create(#{user := #{<<"_id">> := UserId}} = Session, Slug, ChapterId, Input) ->
    {#{<<"_id">> := BookId, <<"authorId">> := AuthorId} = Book, Blocks} =
        published(Session, Slug, ChapterId),
    AuthorId =/= UserId andalso mfw_social:blocked_between(UserId, AuthorId)
        andalso mfw_reply:stop(forbidden),
    Anchor = anchor(UserId, ChapterId, Blocks, Input),
    mfw_rate:allow([{[<<"comment:">>, UserId], ?PER_MINUTE, 60}])
        orelse mfw_reply:stop(rate_limited),
    Doc = #{<<"_id">> => mfw_session:random_id(), <<"bookId">> => BookId,
        <<"chapterId">> => ChapterId, <<"userId">> => UserId,
        <<"text">> => maps:get(<<"text">>, Input), <<"spoiler">> => maps:get(<<"spoiler">>, Input),
        <<"likes">> => 0, <<"createdAt">> => mfw_clock:now_ms()},
    Anchored = maps:merge(Doc, Anchor),
    #{<<"_id">> := Id} = Anchored,
    Reply = maps:with([<<"parentId">>], Anchored),
    ok = mfw_outbox:transaction(fun(Run) ->
        #{<<"n">> := 1} = Run({<<"insert">>, ?COLLECTION, <<"documents">>, [Anchored]}),
        mfw_outbox:event(Run, <<"comment.created">>,
            Reply#{<<"commentId">> => Id, <<"bookId">> => BookId, <<"chapterId">> => ChapterId,
                <<"userId">> => UserId})
    end),
    (view(Session, Book, Blocks, [Anchored]))(Anchored).

-spec delete(mfw_auth:session(), binary()) -> ok.
delete(#{user := #{<<"_id">> := UserId}}, Id) ->
    #{<<"userId">> := Owner, <<"bookId">> := BookId} = stored(Id),
    Owner =:= UserId
        orelse mfw_db:count(<<"books">>, #{<<"_id">> => BookId, <<"authorId">> => UserId}) > 0
        orelse mfw_reply:stop(forbidden),
    remove(#{<<"$or">> => [#{<<"_id">> => Id}, #{<<"parentId">> => Id}]}).

-spec like(mfw_auth:session(), binary()) -> ok.
like(#{user := #{<<"_id">> := UserId}} = Session, Id) ->
    #{<<"userId">> := Owner, <<"bookId">> := BookId} = stored(Id),
    Book = mfw_reply:found(mfw_db:find_one(<<"books">>,
        (mfw_books:listing(Session))#{<<"_id">> => BookId})),
    #{<<"authorId">> := AuthorId} = Book,
    (mfw_social:blocked_between(UserId, Owner) orelse mfw_social:blocked_between(UserId, AuthorId))
        andalso mfw_reply:stop(forbidden),
    Before = mfw_db:count(?LIKES, #{<<"_id">> => <<Id/binary, ":", UserId/binary>>}),
    New = Before =:= 0 andalso mfw_outbox:once(?LIKES, <<Id/binary, ":", UserId/binary>>,
        #{<<"commentId">> => Id, <<"userId">> => UserId}, <<"comment.liked">>,
        #{<<"commentId">> => Id, <<"userId">> => UserId}) =:= ok,
    New andalso mfw_db:update(?COLLECTION, #{<<"_id">> => Id},
        #{<<"$inc">> => #{<<"likes">> => 1}}),
    ok.

-spec unlike(mfw_auth:session(), binary()) -> ok.
unlike(#{user := #{<<"_id">> := UserId}}, Id) ->
    case mfw_db:delete(?LIKES, #{<<"_id">> => <<Id/binary, ":", UserId/binary>>}) of
        0 ->
            ok;
        _ ->
            _ = mfw_db:update(?COLLECTION, #{<<"_id">> => Id},
                #{<<"$inc">> => #{<<"likes">> => -1}}),
            ok
    end.

-spec forget_user(binary()) -> ok.
forget_user(UserId) ->
    ok = liked(UserId),
    case mfw_db:find(?COLLECTION, #{<<"userId">> => UserId},
            #{projection => #{<<"_id">> => 1}, limit => 500}) of
        [] ->
            ok;
        Docs ->
            Ids = [Id || #{<<"_id">> := Id} <- Docs],
            ok = remove(#{<<"$or">> => [#{<<"_id">> => #{<<"$in">> => Ids}},
                #{<<"parentId">> => #{<<"$in">> => Ids}}]}),
            forget_user(UserId)
    end.

-spec moderate(binary()) -> ok.
moderate(Id) ->
    remove(#{<<"$or">> => [#{<<"_id">> => Id}, #{<<"parentId">> => Id}]}).

-spec forget(binary()) -> ok.
forget(BookId) ->
    remove(#{<<"bookId">> => BookId}).

-spec forget_chapter(binary()) -> ok.
forget_chapter(ChapterId) ->
    remove(#{<<"chapterId">> => ChapterId}).

remove(Filter) ->
    Docs = mfw_db:find(?COLLECTION, Filter, #{projection => #{<<"_id">> => 1}}),
    case [Id || #{<<"_id">> := Id} <- Docs] of
        [] ->
            ok;
        Ids ->
            _ = mfw_db:delete(?LIKES, #{<<"commentId">> => #{<<"$in">> => Ids}}),
            _ = mfw_db:delete(?COLLECTION, #{<<"_id">> => #{<<"$in">> => Ids}}),
            remove(Filter)
    end.

liked(UserId) ->
    case mfw_db:take(?LIKES, #{<<"userId">> => UserId}) of
        #{<<"commentId">> := Id} ->
            _ = mfw_db:update(?COLLECTION, #{<<"_id">> => Id},
                #{<<"$inc">> => #{<<"likes">> => -1}}),
            liked(UserId);
        undefined ->
            ok
    end.

stored(Id) ->
    mfw_input:is_id(Id) orelse mfw_reply:stop(not_found),
    mfw_reply:found(mfw_db:find_one(?COLLECTION, #{<<"_id">> => Id})).

published(Session, Slug, ChapterId) ->
    Book = mfw_books:visible(Slug, Session),
    case mfw_books:chapter(Book, ChapterId) of
        #{<<"published">> := #{<<"blocks">> := Blocks}} -> {Book, Blocks};
        _ -> mfw_reply:stop(not_found)
    end.

anchor(UserId, ChapterId, _Blocks, #{<<"parentId">> := ParentId}) ->
    #{<<"userId">> := Owner, <<"chapterId">> := Chapter} = Parent = stored(ParentId),
    Chapter =:= ChapterId andalso not is_map_key(<<"parentId">>, Parent)
        orelse mfw_reply:invalid(parentId, <<"Resposta inválida"/utf8>>),
    mfw_social:blocked_between(UserId, Owner) andalso mfw_reply:stop(forbidden),
    (maps:with([<<"blockId">>, <<"blockHash">>], Parent))#{<<"parentId">> => ParentId};
anchor(_UserId, _ChapterId, Blocks, #{<<"blockId">> := BlockId}) ->
    case [Text || #{<<"id">> := Id, <<"text">> := Text} <- Blocks, Id =:= BlockId] of
        [Text] -> #{<<"blockId">> => BlockId, <<"blockHash">> => hash(Text)};
        [] -> mfw_reply:invalid(blockId, <<"Parágrafo inexistente"/utf8>>)
    end;
anchor(_UserId, _ChapterId, _Blocks, _Input) ->
    #{}.

view(Session, #{<<"authorId">> := AuthorId}, Blocks, Docs) ->
    Users = mfw_users:by_ids([Id || #{<<"userId">> := Id} <- Docs]),
    Hashes = maps:from_list([{Id, hash(Text)} || #{<<"id">> := Id, <<"text">> := Text} <- Blocks]),
    Viewer = viewer(Session),
    Liked = liked(Viewer, [Id || #{<<"_id">> := Id} <- Docs]),
    fun(#{<<"_id">> := Id, <<"userId">> := Owner} = Doc) ->
        BlockId = maps:get(<<"blockId">>, Doc, null),
        #{<<"username">> := Username, <<"name">> := Name} = map_get(Owner, Users),
        #{
            id => Id,
            author => #{username => Username, name => Name},
            byBookAuthor => Owner =:= AuthorId,
            text => maps:get(<<"text">>, Doc),
            spoiler => maps:get(<<"spoiler">>, Doc),
            blockId => BlockId,
            changed => BlockId =/= null
                andalso maps:get(BlockId, Hashes, gone) =/= maps:get(<<"blockHash">>, Doc),
            likes => maps:get(<<"likes">>, Doc),
            liked => lists:member(Id, Liked),
            canDelete => Viewer =:= Owner orelse Viewer =:= AuthorId,
            createdAt => mfw_page:time(maps:get(<<"createdAt">>, Doc) div 1000)
        }
    end.

viewer(#{user := #{<<"_id">> := Id}}) -> Id;
viewer(anonymous) -> anonymous.

liked(anonymous, _Ids) ->
    [];
liked(UserId, Ids) ->
    Keys = [<<Id/binary, ":", UserId/binary>> || Id <- Ids],
    [Id || #{<<"commentId">> := Id}
        <- mfw_db:find(?LIKES, #{<<"_id">> => #{<<"$in">> => Keys}}, #{})].

hidden(#{user := #{<<"_id">> := UserId}}) ->
    [Id || #{<<"blockedId">> := Id}
        <- mfw_db:find(<<"blocks">>, #{<<"blockerId">> => UserId}, #{})]
    ++ [Id || #{<<"blockerId">> := Id}
        <- mfw_db:find(<<"blocks">>, #{<<"blockedId">> => UserId}, #{})];
hidden(anonymous) ->
    [].

hash(Text) ->
    binary:encode_hex(crypto:hash(sha256, Text)).
