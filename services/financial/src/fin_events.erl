-module(fin_events).

-export([handle/1]).

-spec handle(map()) -> processed | duplicate.
handle(#{<<"id">> := Id, <<"type">> := <<"account.deletion_requested">> = Type,
        <<"data">> := #{<<"userId">> := UserId}}) when is_binary(Id), is_binary(UserId) ->
    ok = case fin_subscriptions:cancel(UserId) of
        ok -> ok;
        {error, not_found} -> ok;
        {error, unavailable} -> throw(unavailable)
    end,
    fin_db:transaction(fun(Connection) ->
        case fin_db:query(Connection,
                "INSERT INTO processed_events (event_id, type) VALUES ($1, $2) "
                "ON CONFLICT DO NOTHING", [Id, Type]) of
            {1, _} -> processed;
            {0, _} -> duplicate
        end
    end);
handle(#{<<"id">> := Id, <<"type">> := Type} = Event) when is_binary(Id), is_binary(Type) ->
    fin_db:transaction(fun(Connection) ->
        case fin_db:query(Connection,
                "INSERT INTO processed_events (event_id, type) VALUES ($1, $2) "
                "ON CONFLICT DO NOTHING", [Id, Type]) of
            {1, _} ->
                ok = apply_event(Connection, Type, Event),
                processed;
            {0, _} ->
                duplicate
        end
    end).

apply_event(Connection, <<"reading.credited">>, #{<<"id">> := Id, <<"occurredAt">> := At,
        <<"data">> := #{<<"userId">> := User, <<"bookId">> := Book,
            <<"chapterId">> := Chapter, <<"authorId">> := Author,
            <<"milliseconds">> := Milliseconds}})
        when is_binary(At), is_binary(User), is_binary(Book), is_binary(Chapter),
            is_binary(Author), is_integer(Milliseconds), Milliseconds > 0 ->
    {1, _} = fin_db:query(Connection,
        "INSERT INTO reading_credits (event_id, user_id, book_id, chapter_id, author_id, "
        "milliseconds, occurred_at) VALUES ($1, $2, $3, $4, $5, $6, $7::text::timestamptz)",
        [Id, User, Book, Chapter, Author, Milliseconds, At]),
    ok.
