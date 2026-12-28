-module(mfw_studio_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-define(AGES, [<<"Livre">>, <<"12+">>, <<"14+">>, <<"16+">>, <<"18+">>]).
-define(MAX_CHAPTERS, 1000).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(list, _Request, #{user := #{<<"_id">> := UserId}}) ->
    Books = mfw_db:find(<<"books">>,
        #{<<"authorId">> => UserId,
            <<"state">> => #{<<"$nin">> => [<<"purging">>, <<"purged">>]}},
        #{sort => {<<"createdAt">>, -1}}),
    {ok, #{items => [own_summary(Book, Summary)
        || {Book, Summary} <- lists:zip(Books, mfw_books:summaries(Books))]}};
handle(create, Request, #{user := #{<<"_id">> := UserId} = User}) ->
    create(UserId, metadata(Request, User, #{}));
handle(show, Request, Session) ->
    {ok, own_book(mfw_books:owned(slug(Request), Session))};
handle(update, Request, #{user := User} = Session) ->
    #{<<"_id">> := Id} = Book = editable(Request, Session),
    Fields = metadata(Request, User, #{<<"version">> => {int, 0, 1000000000}}),
    maps:get(<<"moderatedAge">>, Book, maps:get(<<"age">>, Fields)) =:= maps:get(<<"age">>, Fields)
        orelse mfw_reply:invalid(age, <<"Classificação definida pela moderação"/utf8>>),
    {Version, Changes} = maps:take(<<"version">>, Fields),
    {ok, own_book(versioned(<<"books">>, Id, Version, #{<<"$set">> => searchable(Changes)}))};
handle(cover, Request, #{user := #{<<"_id">> := UserId}} = Session) ->
    #{<<"_id">> := Id} = Book = editable(Request, Session),
    #{<<"uploadId">> := UploadId} = mfw_input:body(Request, #{<<"uploadId">> => {string, 64}}),
    Key = mfw_uploads:claim(UserId, <<"cover">>, UploadId),
    1 = mfw_db:update(<<"books">>, #{<<"_id">> => Id}, #{<<"$set">> => #{<<"cover">> => Key}}),
    ok = case Book of
        #{<<"cover">> := Old} -> mfw_s3:delete(Old);
        _ -> ok
    end,
    {ok, own_book(mfw_books:owned(slug(Request), Session))};
handle(add_chapter, Request, Session) ->
    #{<<"_id">> := BookId, <<"chapterOrder">> := Order} = editable(Request, Session),
    #{<<"title">> := Title} = mfw_input:body(Request, #{<<"title">> => {text, 1, 120}}),
    length(Order) < ?MAX_CHAPTERS orelse mfw_reply:stop(conflict),
    Chapter = #{<<"_id">> => mfw_session:random_id(), <<"bookId">> => BookId, <<"title">> => Title,
        <<"blocks">> => [], <<"version">> => 0},
    ok = mfw_db:insert(<<"chapters">>, Chapter),
    1 = mfw_db:update(<<"books">>, #{<<"_id">> => BookId}, #{
        <<"$push">> => #{<<"chapterOrder">> => maps:get(<<"_id">>, Chapter)},
        <<"$inc">> => #{<<"version">> => 1}
    }),
    {created, draft(Chapter)};
handle(chapter, Request, Session) ->
    {ok, draft(own_chapter(Request, Session))};
handle(save_chapter, Request, Session) ->
    #{<<"_id">> := Id} = own_chapter(Request, Session),
    Block = {object, #{<<"id">> => {pattern, "^[A-Za-z0-9_-]+$", 64}, <<"text">> => {string, 20000}}},
    #{<<"title">> := Title, <<"blocks">> := Blocks, <<"version">> := Version} = mfw_input:body(
        Request,
        #{<<"title">> => {text, 1, 120}, <<"blocks">> => {list, Block, 2000},
            <<"version">> => {int, 0, 1000000000}},
        1048576
    ),
    Ids = [BlockId || #{<<"id">> := BlockId} <- Blocks],
    length(lists:usort(Ids)) =:= length(Ids) orelse
        mfw_reply:invalid(blocks, <<"Parágrafos com identificador repetido"/utf8>>),
    Set = #{<<"$set">> => #{<<"title">> => Title, <<"blocks">> => Blocks}},
    {ok, draft(versioned(<<"chapters">>, Id, Version, Set))};
handle(delete_chapter, Request, Session) ->
    #{<<"_id">> := BookId} = editable(Request, Session),
    #{<<"_id">> := Id} = own_chapter(Request, Session),
    1 = mfw_db:update(<<"books">>, #{<<"_id">> => BookId}, #{
        <<"$pull">> => #{<<"chapterOrder">> => Id}, <<"$inc">> => #{<<"version">> => 1}
    }),
    _ = mfw_db:delete(<<"chapters">>, #{<<"_id">> => Id}),
    ok = mfw_comments:forget_chapter(Id),
    ok = unpublish_empty(BookId),
    no_content;
handle(order, Request, Session) ->
    #{<<"_id">> := BookId, <<"chapterOrder">> := Order} = editable(Request, Session),
    #{<<"chapterIds">> := Ids, <<"version">> := Version} = mfw_input:body(Request, #{
        <<"chapterIds">> => {list, {string, 64}, ?MAX_CHAPTERS},
        <<"version">> => {int, 0, 1000000000}
    }),
    lists:sort(Ids) =:= lists:sort(Order) orelse
        mfw_reply:invalid(chapterIds, <<"A lista não corresponde aos capítulos"/utf8>>),
    Set = #{<<"$set">> => #{<<"chapterOrder">> => Ids}},
    {ok, own_book(versioned(<<"books">>, BookId, Version, Set))};
handle(publish_chapter, Request, Session) ->
    #{<<"_id">> := Id, <<"title">> := Title, <<"blocks">> := Blocks, <<"version">> := Version} =
        Before = own_chapter(Request, Session),
    lists:any(fun(#{<<"text">> := Text}) -> string:trim(Text) =/= <<>> end, Blocks) orelse
        mfw_reply:invalid(blocks, <<"Escreva algo antes de publicar"/utf8>>),
    Published = #{<<"title">> => Title, <<"blocks">> => Blocks,
        <<"minutes">> => mfw_books:minutes(Blocks), <<"version">> => Version,
        <<"at">> => mfw_clock:now()},
    #{<<"_id">> := BookId, <<"authorId">> := AuthorId, <<"state">> := State} =
        mfw_books:owned(slug(Request), Session),
    First = State =:= <<"published">> andalso not is_map_key(<<"published">>, Before),
    Chapter = mfw_outbox:transaction(fun(Run) ->
        #{<<"value">> := Updated} = Run({<<"findAndModify">>, <<"chapters">>,
            <<"query">>, #{<<"_id">> => Id},
            <<"update">>, #{<<"$set">> => #{<<"published">> => Published}}, <<"new">>, true}),
        First andalso mfw_outbox:event(Run, <<"chapter.published">>,
            #{<<"chapterId">> => Id, <<"bookId">> => BookId, <<"authorId">> => AuthorId}),
        Updated
    end),
    {ok, draft(Chapter)};
handle(unpublish_chapter, Request, Session) ->
    #{<<"_id">> := BookId} = mfw_books:owned(slug(Request), Session),
    #{<<"_id">> := Id} = own_chapter(Request, Session),
    {ok, Chapter} = mfw_db:modify(<<"chapters">>, #{<<"_id">> => Id},
        #{<<"$unset">> => #{<<"published">> => <<>>}}),
    ok = unpublish_empty(BookId),
    {ok, draft(Chapter)};
handle(Action, Request, #{user := #{<<"_id">> := UserId}} = Session) when
    Action =:= archive; Action =:= unarchive; Action =:= schedule_deletion;
    Action =:= cancel_deletion
->
    Book = mfw_books:owned(slug(Request), Session),
    {ok, own_book(mfw_lifecycle:Action(Book, UserId))};
handle(publish, Request, Session) ->
    #{<<"_id">> := Id, <<"state">> := State} = Book = mfw_books:owned(slug(Request), Session),
    State =:= <<"draft">> orelse State =:= <<"published">> orelse mfw_reply:stop(conflict),
    lists:any(fun(Chapter) -> is_map_key(<<"published">>, Chapter) end, mfw_books:chapters(Book))
        orelse mfw_reply:invalid(chapters, <<"Publique ao menos um capítulo"/utf8>>),
    At = maps:get(<<"publishedAt">>, Book, mfw_clock:now()),
    #{<<"authorId">> := AuthorId} = Book,
    Published = mfw_outbox:transaction(fun(Run) ->
        #{<<"value">> := Updated} = Run({<<"findAndModify">>, <<"books">>,
            <<"query">>, #{<<"_id">> => Id, <<"state">> => State},
            <<"update">>, #{<<"$set">> => #{<<"state">> => <<"published">>, <<"publishedAt">> => At}},
            <<"new">>, true}),
        is_map_key(<<"publishedAt">>, Book) orelse mfw_outbox:event(Run, <<"book.published">>,
            #{<<"bookId">> => Id, <<"authorId">> => AuthorId}),
        Updated
    end),
    {ok, own_book(Published)}.

slug(Request) ->
    cowboy_req:binding(slug, Request).

unpublish_empty(BookId) ->
    case mfw_db:count(<<"chapters">>, #{<<"bookId">> => BookId,
        <<"published">> => #{<<"$exists">> => true}}) of
        0 ->
            _ = mfw_db:update(<<"books">>, #{<<"_id">> => BookId, <<"state">> => <<"published">>},
                #{<<"$set">> => #{<<"state">> => <<"draft">>}}),
            ok;
        _ ->
            ok
    end.

metadata(Request, User, Extra) ->
    Spec = Extra#{
        <<"title">> => {text, 1, 120},
        <<"synopsis">> => {text, 0, 2000},
        <<"category">> => {enum, mfw_categories:all()},
        <<"tags">> => {list, {text, 1, 30}, 10},
        <<"age">> => {enum, ?AGES},
        <<"warnings">> => {list, {text, 1, 40}, 10}
    },
    Fields = mfw_input:body(Request, Spec),
    maps:get(<<"age">>, Fields) =:= <<"18+">> andalso not mfw_age:adult(User)
        andalso mfw_reply:invalid(age, <<"Só maiores de 18 anos publicam obras 18+"/utf8>>),
    Fields.

create(UserId, Fields) ->
    create(UserId, Fields, mfw_books:slug(maps:get(<<"title">>, Fields)), 5).

create(UserId, Fields, Slug, Attempts) when Attempts > 0 ->
    Book = (searchable(Fields))#{<<"_id">> => mfw_session:random_id(), <<"slug">> => Slug,
        <<"authorId">> => UserId, <<"state">> => <<"draft">>, <<"chapterOrder">> => [],
        <<"version">> => 0, <<"createdAt">> => mfw_clock:now()},
    case mfw_db:insert(<<"books">>, Book) of
        ok ->
            {created, own_book(Book)};
        duplicate ->
            Suffix = string:lowercase(binary:encode_hex(crypto:strong_rand_bytes(3))),
            Base = mfw_books:slug(maps:get(<<"title">>, Fields)),
            create(UserId, Fields, <<Base/binary, "-", Suffix/binary>>, Attempts - 1)
    end.

searchable(#{<<"title">> := Title, <<"tags">> := Tags} = Fields) ->
    Fields#{<<"search">> => mfw_search:normalize(lists:join($\s, [Title | Tags]))}.

versioned(Collection, Id, Version, Update) ->
    case mfw_db:modify(Collection, #{<<"_id">> => Id, <<"version">> => Version},
        Update#{<<"$inc">> => #{<<"version">> => 1}}) of
        {ok, Doc} -> Doc;
        not_matched -> mfw_reply:stop(conflict)
    end.

editable(Request, Session) ->
    case mfw_books:owned(slug(Request), Session) of
        #{<<"state">> := State} when State =:= <<"deleted">> ->
            mfw_reply:stop(conflict);
        Book ->
            Book
    end.

own_chapter(Request, Session) ->
    Book = editable(Request, Session),
    mfw_books:chapter(Book, cowboy_req:binding(chapter, Request)).

own_summary(#{<<"state">> := State, <<"chapterOrder">> := Order}, Summary) ->
    Summary#{state => State, chapterCount => length(Order)}.

own_book(#{<<"state">> := State, <<"version">> := Version} = Book) ->
    Chapters = [chapter_status(Chapter) || Chapter <- mfw_books:chapters(Book)],
    DeleteAt =
        case Book of
            #{<<"deleteAt">> := At} -> mfw_page:time(At);
            _ -> null
        end,
    (mfw_books:view(Book, Chapters))#{state => State, version => Version, deleteAt => DeleteAt}.

chapter_status(#{<<"_id">> := Id, <<"title">> := Title, <<"version">> := Version} = Chapter) ->
    Status =
        case Chapter of
            #{<<"published">> := #{<<"version">> := Version}} -> <<"published">>;
            #{<<"published">> := _} -> <<"changed">>;
            _ -> <<"draft">>
        end,
    #{id => Id, title => Title, status => Status}.

draft(#{<<"blocks">> := Blocks, <<"version">> := Version} = Chapter) ->
    (chapter_status(Chapter))#{blocks => Blocks, version => Version}.
