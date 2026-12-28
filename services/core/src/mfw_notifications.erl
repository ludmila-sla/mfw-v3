-module(mfw_notifications).

-export([handle/1, page/2, read_all/1, preferences/1, set_preferences/2, forget/1]).

-define(COLLECTION, <<"notifications">>).
-define(BATCH, 500).

-spec handle(map()) -> ok.
handle(#{<<"type">> := <<"follower.added">>, <<"data">> := Data}) ->
    #{<<"followerId">> := Follower, <<"authorId">> := Author} = Data,
    notify(<<"follower">>, [Author], Follower, Follower, #{});
handle(#{<<"type">> := <<"comment.created">>, <<"data">> := Data}) ->
    #{<<"commentId">> := Id, <<"bookId">> := BookId, <<"chapterId">> := ChapterId,
        <<"userId">> := Actor} = Data,
    Fields = #{<<"bookId">> => BookId, <<"chapterId">> => ChapterId, <<"commentId">> => Id},
    Replied = case Data of
        #{<<"parentId">> := ParentId} -> owner(<<"comments">>, ParentId, <<"userId">>);
        _ -> []
    end,
    ok = notify(<<"reply">>, Replied, Actor, Id, Fields),
    notify(<<"comment">>, owner(<<"books">>, BookId, <<"authorId">>) -- Replied, Actor, Id, Fields);
handle(#{<<"type">> := <<"comment.liked">>, <<"data">> := Data}) ->
    #{<<"commentId">> := Id, <<"userId">> := Actor} = Data,
    case mfw_db:find_one(<<"comments">>, #{<<"_id">> => Id}) of
        #{<<"userId">> := Owner, <<"bookId">> := BookId, <<"chapterId">> := ChapterId} ->
            notify(<<"like">>, [Owner], Actor, <<Id/binary, "-", Actor/binary>>,
                #{<<"bookId">> => BookId, <<"chapterId">> => ChapterId, <<"commentId">> => Id});
        undefined ->
            ok
    end;
handle(#{<<"type">> := <<"chapter.published">>, <<"data">> := Data}) ->
    #{<<"chapterId">> := ChapterId, <<"bookId">> := BookId, <<"authorId">> := Author} = Data,
    fan_out(<<"favorites">>, #{<<"bookId">> => BookId}, <<"userId">>, <<>>,
        fun(Recipients) ->
            notify(<<"chapter">>, Recipients, Author, ChapterId,
                #{<<"bookId">> => BookId, <<"chapterId">> => ChapterId})
        end);
handle(#{<<"type">> := <<"book.published">>, <<"data">> := Data}) ->
    #{<<"bookId">> := BookId, <<"authorId">> := Author} = Data,
    fan_out(<<"follows">>, #{<<"followeeId">> => Author}, <<"followerId">>, <<>>,
        fun(Recipients) ->
            notify(<<"book">>, Recipients, Author, BookId, #{<<"bookId">> => BookId})
        end);
handle(#{<<"type">> := _}) ->
    ok.

owner(Collection, Id, Field) ->
    case mfw_db:find_one(Collection, #{<<"_id">> => Id}) of
        #{Field := Owner} -> [Owner];
        undefined -> []
    end.

fan_out(Collection, Filter, Field, Last, Fun) ->
    Docs = mfw_db:find(Collection, Filter#{<<"_id">> => #{<<"$gt">> => Last}},
        #{sort => {<<"_id">>, 1}, limit => ?BATCH}),
    case Docs of
        [] ->
            ok;
        _ ->
            ok = Fun([UserId || #{Field := UserId} <- Docs]),
            #{<<"_id">> := Next} = lists:last(Docs),
            fan_out(Collection, Filter, Field, Next, Fun)
    end.

notify(_Type, [], _Actor, _Subject, _Fields) ->
    ok;
notify(Type, Recipients, Actor, Subject, Fields) ->
    Blocked = blocked(Actor),
    Users = mfw_users:by_ids(Recipients),
    Now = mfw_clock:now_ms(),
    Docs = [
        {<<Id/binary, ":", Type/binary, ":", Subject/binary>>,
            Fields#{<<"userId">> => Id, <<"type">> => Type, <<"actorId">> => Actor,
                <<"createdAt">> => Now, <<"read">> => false}}
     || Id <- Recipients, Id =/= Actor, not sets:is_element(Id, Blocked),
        is_map_key(Id, Users), wants(map_get(Id, Users), Type)
    ],
    mfw_db:insert_missing(?COLLECTION, Docs).

blocked(UserId) ->
    Out = mfw_db:find(<<"blocks">>, #{<<"blockerId">> => UserId}, #{}),
    In = mfw_db:find(<<"blocks">>, #{<<"blockedId">> => UserId}, #{}),
    sets:from_list([Id || #{<<"blockedId">> := Id} <- Out] ++ [Id || #{<<"blockerId">> := Id} <- In]).

wants(User, Type) ->
    maps:get(preference(Type), maps:get(<<"notify">>, User, #{}), true).

preference(<<"follower">>) -> <<"followers">>;
preference(<<"comment">>) -> <<"comments">>;
preference(<<"reply">>) -> <<"comments">>;
preference(<<"like">>) -> <<"likes">>;
preference(<<"chapter">>) -> <<"chapters">>;
preference(<<"book">>) -> <<"books">>.

-spec preferences(mfw_auth:session()) -> #{binary() => boolean()}.
preferences(#{user := User}) ->
    Defaults = maps:from_keys(
        [<<"followers">>, <<"comments">>, <<"likes">>, <<"chapters">>, <<"books">>], true),
    maps:merge(Defaults, maps:get(<<"notify">>, User, #{})).

-spec set_preferences(mfw_auth:session(), #{binary() => boolean()}) -> ok.
set_preferences(#{user := #{<<"_id">> := UserId}}, Preferences) ->
    {ok, _} = mfw_users:set(UserId, #{<<"notify">> => Preferences}),
    ok.

-spec read_all(mfw_auth:session()) -> ok.
read_all(#{user := #{<<"_id">> := UserId}}) ->
    _ = mfw_db:update_many(?COLLECTION, #{<<"userId">> => UserId, <<"read">> => false},
        #{<<"$set">> => #{<<"read">> => true}}),
    ok.

-spec forget(binary()) -> ok.
forget(BookId) ->
    _ = mfw_db:delete(?COLLECTION, #{<<"bookId">> => BookId}),
    ok.

-spec page(mfw_auth:session(), cowboy_req:req()) -> map().
page(#{user := #{<<"_id">> := UserId}} = Session, Request) ->
    {Docs, Next} = mfw_page:run(?COLLECTION, #{<<"userId">> => UserId}, <<"createdAt">>, Request),
    Actors = mfw_users:by_ids([Id || #{<<"actorId">> := Id} <- Docs]),
    Books = mfw_library:readable([Id || #{<<"bookId">> := Id} <- Docs], Session),
    Chapters = mfw_feed:chapter_titles([Id || #{<<"chapterId">> := Id} <- Docs]),
    Comments = existing([Id || #{<<"commentId">> := Id} <- Docs]),
    Blocked = blocked(UserId),
    Items = [item(Doc, Actors, Books, Chapters)
     || #{<<"actorId">> := Actor} = Doc <- Docs,
        is_map_key(Actor, Actors), not sets:is_element(Actor, Blocked),
        available(<<"bookId">>, Doc, Books), available(<<"chapterId">>, Doc, Chapters),
        available(<<"commentId">>, Doc, Comments)],
    Unread = mfw_db:count(?COLLECTION, #{<<"userId">> => UserId, <<"read">> => false}),
    #{items => Items, nextCursor => Next, unread => Unread}.

existing(Ids) ->
    Docs = mfw_db:find(<<"comments">>, #{<<"_id">> => #{<<"$in">> => Ids}},
        #{projection => #{<<"_id">> => 1}}),
    maps:from_keys([Id || #{<<"_id">> := Id} <- Docs], true).

available(Field, Doc, Found) ->
    case Doc of
        #{Field := Id} -> is_map_key(Id, Found);
        _ -> true
    end.

item(#{<<"_id">> := Id, <<"type">> := Type, <<"actorId">> := ActorId, <<"createdAt">> := At,
        <<"read">> := Read} = Doc, Actors, Books, Chapters) ->
    #{<<"username">> := Username, <<"name">> := Name} = map_get(ActorId, Actors),
    Item = #{id => Id, type => Type, createdAt => mfw_page:time(At div 1000), read => Read,
        actor => #{username => Username, name => Name}},
    WithBook = case Doc of
        #{<<"bookId">> := BookId} ->
            {_, #{slug := Slug, title := Title}} = map_get(BookId, Books),
            Item#{book => #{slug => Slug, title => Title}};
        _ ->
            Item
    end,
    case Doc of
        #{<<"chapterId">> := ChapterId} ->
            WithBook#{chapter => #{id => ChapterId, title => map_get(ChapterId, Chapters)}};
        _ ->
            WithBook
    end.
