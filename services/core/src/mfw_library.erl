-module(mfw_library).

-export([progress_page/2, progress/2, save_progress/3, history_page/2, favorites_page/2,
    favorite/2, add_favorite/2, remove_favorite/2, bookmarks_page/3, add_bookmark/4,
    remove_bookmark/4, forget/1, readable/2]).

-define(MAX_BOOKMARKS, 500).
-define(MAX_FAVORITES, 1000).

-spec progress_page(mfw_auth:session(), cowboy_req:req()) -> map().
progress_page(Session, Request) ->
    page(<<"progress">>, Session, <<"readAt">>, Request, fun position/3).

-spec progress(mfw_auth:session(), binary()) -> map().
progress(Session, Slug) ->
    #{<<"_id">> := BookId} = Book = mfw_books:visible(Slug, Session),
    Doc = mfw_db:find_one(<<"progress">>, #{<<"_id">> => key([user_id(Session), BookId])}),
    position(mfw_reply:found(Doc), mfw_books:summary(Book), Book).

-spec save_progress(mfw_auth:session(), binary(), map()) -> map().
save_progress(Session, Slug, #{<<"chapterId">> := ChapterId, <<"blockId">> := BlockId,
        <<"percent">> := Percent, <<"readAt">> := Instant}) ->
    ReadAt = min(instant(Instant), mfw_clock:now_ms()),
    #{<<"_id">> := BookId} = Book = mfw_books:visible(Slug, Session),
    ok = published_block(Book, ChapterId, BlockId),
    UserId = user_id(Session),
    Doc = latest(<<"progress">>, key([UserId, BookId]), ReadAt,
        #{<<"userId">> => UserId, <<"bookId">> => BookId, <<"chapterId">> => ChapterId,
            <<"blockId">> => BlockId, <<"percent">> => Percent}),
    _ = latest(<<"history">>, key([UserId, ChapterId]), ReadAt,
        #{<<"userId">> => UserId, <<"bookId">> => BookId, <<"chapterId">> => ChapterId}),
    position(Doc, mfw_books:summary(Book), Book).

-spec history_page(mfw_auth:session(), cowboy_req:req()) -> map().
history_page(Session, Request) ->
    page(<<"history">>, Session, <<"readAt">>, Request,
        fun(#{<<"chapterId">> := ChapterId, <<"readAt">> := ReadAt}, Summary, Book) ->
            #{book => Summary, chapterId => ChapterId,
                chapterNumber => number(Book, ChapterId), readAt => time(ReadAt)}
        end).

-spec favorites_page(mfw_auth:session(), cowboy_req:req()) -> map().
favorites_page(Session, Request) ->
    page(<<"favorites">>, Session, <<"createdAt">>, Request, fun(_, Summary, _) -> Summary end).

-spec favorite(mfw_auth:session(), binary()) -> boolean().
favorite(Session, Slug) ->
    #{<<"_id">> := BookId} = existing(Slug),
    mfw_db:count(<<"favorites">>, #{<<"_id">> => key([user_id(Session), BookId])}) > 0.

-spec add_favorite(mfw_auth:session(), binary()) -> ok.
add_favorite(Session, Slug) ->
    #{<<"_id">> := BookId} = mfw_books:visible(Slug, Session),
    UserId = user_id(Session),
    ok = under(<<"favorites">>, #{<<"userId">> => UserId}, ?MAX_FAVORITES),
    mark(<<"favorites">>, key([UserId, BookId]), #{<<"userId">> => UserId, <<"bookId">> => BookId}).

-spec remove_favorite(mfw_auth:session(), binary()) -> ok.
remove_favorite(Session, Slug) ->
    #{<<"_id">> := BookId} = existing(Slug),
    _ = mfw_db:delete(<<"favorites">>, #{<<"_id">> => key([user_id(Session), BookId])}),
    ok.

-spec bookmarks_page(mfw_auth:session(), binary(), cowboy_req:req()) -> map().
bookmarks_page(Session, Slug, Request) ->
    #{<<"_id">> := BookId} = existing(Slug),
    Filter = #{<<"userId">> => user_id(Session), <<"bookId">> => BookId},
    {Docs, Next} = mfw_page:run(<<"bookmarks">>, Filter, <<"createdAt">>, Request),
    Items = [#{chapterId => ChapterId, blockId => BlockId, createdAt => time(At)}
        || #{<<"chapterId">> := ChapterId, <<"blockId">> := BlockId, <<"createdAt">> := At} <- Docs],
    #{items => Items, nextCursor => Next}.

-spec add_bookmark(mfw_auth:session(), binary(), binary(), binary()) -> ok.
add_bookmark(Session, Slug, ChapterId, BlockId) ->
    #{<<"_id">> := BookId} = Book = mfw_books:visible(Slug, Session),
    ok = published_block(Book, ChapterId, BlockId),
    UserId = user_id(Session),
    ok = under(<<"bookmarks">>, #{<<"userId">> => UserId, <<"bookId">> => BookId}, ?MAX_BOOKMARKS),
    mark(<<"bookmarks">>, key([UserId, ChapterId, BlockId]), #{<<"userId">> => UserId,
        <<"bookId">> => BookId, <<"chapterId">> => ChapterId, <<"blockId">> => BlockId}).

-spec remove_bookmark(mfw_auth:session(), binary(), binary(), binary()) -> ok.
remove_bookmark(Session, Slug, ChapterId, BlockId) ->
    #{<<"_id">> := BookId} = existing(Slug),
    _ = mfw_db:delete(<<"bookmarks">>,
        #{<<"_id">> => key([user_id(Session), ChapterId, BlockId]), <<"bookId">> => BookId}),
    ok.

-spec forget(binary()) -> ok.
forget(BookId) ->
    lists:foreach(fun(Collection) ->
        _ = mfw_db:delete(Collection, #{<<"bookId">> => BookId})
    end, [<<"progress">>, <<"history">>, <<"favorites">>, <<"bookmarks">>]),
    _ = mfw_db:update_many(<<"lists">>, #{<<"bookIds">> => BookId},
        #{<<"$pull">> => #{<<"bookIds">> => BookId}}),
    ok.

-spec readable([binary()], mfw_auth:session()) -> #{binary() => {map(), map()}}.
readable([], _Session) ->
    #{};
readable(Ids, Session) ->
    Filter = (mfw_books:listing(Session))#{<<"_id">> => #{<<"$in">> => Ids}},
    Books = mfw_db:find(<<"books">>, Filter, #{}),
    maps:from_list([{Id, {Book, Summary}} || {#{<<"_id">> := Id} = Book, Summary}
        <- lists:zip(Books, mfw_books:summaries(Books))]).

page(Collection, Session, Field, Request, Build) ->
    {Docs, Next} = mfw_page:run(Collection, #{<<"userId">> => user_id(Session)}, Field, Request),
    Books = readable([Id || #{<<"bookId">> := Id} <- Docs], Session),
    Items = [Build(Doc, Summary, Book)
        || #{<<"bookId">> := Id} = Doc <- Docs, is_map_key(Id, Books),
            {Book, Summary} <- [map_get(Id, Books)]],
    #{items => Items, nextCursor => Next}.

position(#{<<"chapterId">> := ChapterId, <<"blockId">> := BlockId, <<"percent">> := Percent,
        <<"readAt">> := ReadAt}, Summary, Book) ->
    #{book => Summary, chapterId => ChapterId, chapterNumber => number(Book, ChapterId),
        blockId => BlockId, percent => Percent, readAt => time(ReadAt)}.

number(#{<<"chapterOrder">> := Order}, ChapterId) ->
    case index_of(ChapterId, Order, 1) of
        0 -> null;
        Position -> Position
    end.

index_of(_, [], _) -> 0;
index_of(Value, [Value | _], Position) -> Position;
index_of(Value, [_ | Rest], Position) -> index_of(Value, Rest, Position + 1).

latest(Collection, Id, ReadAt, Fields) ->
    Filter = #{<<"_id">> => Id, <<"readAt">> => #{<<"$lte">> => ReadAt}},
    Update = #{<<"$set">> => Fields#{<<"readAt">> => ReadAt}},
    case mfw_db:modify(Collection, Filter, Update, true) of
        {ok, Doc} -> Doc;
        duplicate -> mfw_db:find_one(Collection, #{<<"_id">> => Id})
    end.

mark(Collection, Id, Fields) ->
    _ = mfw_db:upsert(Collection, #{<<"_id">> => Id},
        #{<<"$setOnInsert">> => Fields#{<<"createdAt">> => mfw_clock:now_ms()}}),
    ok.

under(Collection, Filter, Max) ->
    case mfw_db:count(Collection, Filter) < Max of
        true -> ok;
        false -> mfw_reply:stop(conflict)
    end.

existing(Slug) ->
    Filter = #{<<"slug">> => Slug,
        <<"state">> => #{<<"$nin">> => [<<"purging">>, <<"purged">>]}},
    mfw_reply:found(mfw_db:find_one(<<"books">>, Filter)).

published_block(Book, ChapterId, BlockId) ->
    case mfw_books:chapter(Book, ChapterId) of
        #{<<"published">> := #{<<"blocks">> := Blocks}} ->
            case lists:any(fun(#{<<"id">> := Id}) -> Id =:= BlockId end, Blocks) of
                true -> ok;
                false -> mfw_reply:invalid(<<"blockId">>, <<"Parágrafo inexistente"/utf8>>)
            end;
        _ ->
            mfw_reply:stop(not_found)
    end.

instant(Text) ->
    try
        calendar:rfc3339_to_system_time(binary_to_list(Text), [{unit, millisecond}])
    catch
        error:_ -> mfw_reply:invalid(<<"readAt">>, <<"Valor inválido"/utf8>>)
    end.

time(Milliseconds) ->
    list_to_binary(calendar:system_time_to_rfc3339(Milliseconds,
        [{unit, millisecond}, {offset, "Z"}])).

key(Parts) ->
    iolist_to_binary(lists:join($:, Parts)).

user_id(#{user := #{<<"_id">> := Id}}) ->
    Id.
