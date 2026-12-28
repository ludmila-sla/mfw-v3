-module(mfw_feed).

-export([handle/1, page/2, chapter_titles/1, forget/1]).

-define(COLLECTION, <<"activities">>).

-spec handle(map()) -> ok.
handle(#{<<"type">> := <<"book.published">>, <<"data">> := Data} = Event) ->
    #{<<"bookId">> := BookId, <<"authorId">> := Author} = Data,
    record(<<"book">>, BookId, Event, #{<<"authorId">> => Author, <<"bookId">> => BookId});
handle(#{<<"type">> := <<"chapter.published">>, <<"data">> := Data} = Event) ->
    #{<<"chapterId">> := ChapterId, <<"bookId">> := BookId, <<"authorId">> := Author} = Data,
    record(<<"chapter">>, ChapterId, Event,
        #{<<"authorId">> => Author, <<"bookId">> => BookId, <<"chapterId">> => ChapterId});
handle(#{<<"type">> := _}) ->
    ok.

record(Type, Subject, #{<<"occurredAt">> := At}, Fields) ->
    Millis = calendar:rfc3339_to_system_time(binary_to_list(At), [{unit, millisecond}]),
    mfw_db:insert_missing(?COLLECTION,
        [{<<Type/binary, ":", Subject/binary>>, Fields#{<<"type">> => Type, <<"at">> => Millis}}]).

-spec forget(binary()) -> ok.
forget(BookId) ->
    _ = mfw_db:delete(?COLLECTION, #{<<"bookId">> => BookId}),
    ok.

-spec chapter_titles([binary()]) -> #{binary() => binary()}.
chapter_titles(Ids) ->
    Docs = mfw_db:find(<<"chapters">>,
        #{<<"_id">> => #{<<"$in">> => Ids}, <<"published">> => #{<<"$exists">> => true}},
        #{projection => #{<<"published.title">> => 1}}),
    maps:from_list([{Id, Title}
        || #{<<"_id">> := Id, <<"published">> := #{<<"title">> := Title}} <- Docs]).

-spec page(mfw_auth:session(), cowboy_req:req()) -> map().
page(#{user := #{<<"_id">> := UserId}} = Session, Request) ->
    Follows = mfw_db:find(<<"follows">>, #{<<"followerId">> => UserId}, #{}),
    Followed = [Id || #{<<"followeeId">> := Id} <- Follows],
    {Docs, Next} = mfw_page:run(?COLLECTION, #{<<"authorId">> => #{<<"$in">> => Followed}},
        <<"at">>, Request),
    Books = mfw_library:readable([Id || #{<<"bookId">> := Id} <- Docs], Session),
    Chapters = chapter_titles([Id || #{<<"chapterId">> := Id} <- Docs]),
    Items = [item(Doc, Books, Chapters)
     || #{<<"bookId">> := BookId} = Doc <- Docs, is_map_key(BookId, Books),
        not is_map_key(<<"chapterId">>, Doc)
            orelse is_map_key(map_get(<<"chapterId">>, Doc), Chapters)],
    #{items => Items, nextCursor => Next}.

item(#{<<"type">> := Type, <<"bookId">> := BookId, <<"at">> := At} = Doc, Books, Chapters) ->
    {_, Summary} = map_get(BookId, Books),
    Item = #{type => Type, createdAt => mfw_page:time(At div 1000), book => Summary},
    case Doc of
        #{<<"chapterId">> := Id} -> Item#{chapter => #{id => Id, title => map_get(Id, Chapters)}};
        _ -> Item
    end.
