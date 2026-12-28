-module(fin_outbox).

-export([add/3, pending/2, sent/2]).

-spec add(epgsql:connection(), binary(), map()) -> ok.
add(Connection, Type, Data) ->
    {1, _} = fin_db:query(Connection,
        "INSERT INTO outbox (type, data) VALUES ($1, $2::text::jsonb)",
        [Type, iolist_to_binary(json:encode(Data))]),
    ok.

-spec pending(epgsql:connection(), pos_integer()) -> [tuple()].
pending(Connection, Limit) ->
    {_, Rows} = fin_db:query(Connection,
        "SELECT id::text, type, data::text, "
        "to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS.MS\"Z\"') "
        "FROM outbox WHERE sent_at IS NULL ORDER BY created_at LIMIT $1 "
        "FOR UPDATE SKIP LOCKED", [Limit]),
    Rows.

-spec sent(epgsql:connection(), binary()) -> ok.
sent(Connection, Id) ->
    {1, _} = fin_db:query(Connection,
        "UPDATE outbox SET sent_at = now() WHERE id = $1::text::uuid", [Id]),
    ok.
