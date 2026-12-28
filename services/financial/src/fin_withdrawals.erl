-module(fin_withdrawals).

-export([request/4, list/1]).

-spec request(binary(), term(), term(), term()) ->
    {ok, map()} | {error, validation_failed | conflict | unavailable}.
request(Author, Id, Amount, Key)
        when is_binary(Id), byte_size(Id) >= 8, byte_size(Id) =< 64,
            is_integer(Amount), Amount > 0, Amount =< 100000000000,
            is_binary(Key), byte_size(Key) >= 5, byte_size(Key) =< 140 ->
    case persistent_term:get(fin_config) of
        #{payment_provider := undefined} ->
            {error, unavailable};
        #{payment_provider := Provider} ->
            Withdrawal = <<Author/binary, ":", Id/binary>>,
            case reserve(Withdrawal, Author, Amount, Key) of
                requested ->
                    ok = finish(Withdrawal, Author, Amount,
                        Provider:payout(Withdrawal, Amount, Key)),
                    {ok, find(Withdrawal)};
                done ->
                    {ok, find(Withdrawal)};
                Refused ->
                    Refused
            end
    end;
request(_, _, _, _) ->
    {error, validation_failed}.

-spec list(binary()) -> [map()].
list(Author) ->
    select("WHERE author_id = $1 ORDER BY created_at DESC LIMIT 50", Author).

reserve(Id, Author, Amount, Key) ->
    try
        fin_db:transaction(fun(Connection) ->
            case fin_db:query(Connection,
                    "INSERT INTO withdrawals (id, author_id, amount_cents, pix_key, status) "
                    "VALUES ($1, $2, $3, $4, 'requested') ON CONFLICT (id) DO NOTHING",
                    [Id, Author, Amount, Key]) of
                {1, _} ->
                    case fin_ledger:post(Connection, <<"withdrawal:", Id/binary>>,
                            <<"withdrawal">>, [{<<"author:", Author/binary>>, -Amount},
                                {<<"payout">>, Amount}]) of
                        posted -> requested
                    end;
                {0, _} ->
                    case fin_db:query(Connection,
                            "SELECT amount_cents, pix_key, status FROM withdrawals "
                            "WHERE id = $1", [Id]) of
                        {1, [{Amount, Key, <<"requested">>}]} -> requested;
                        {1, [{Amount, Key, _}]} -> done;
                        _ -> {error, conflict}
                    end
            end
        end)
    catch
        throw:{ledger, insufficient_funds} -> {error, conflict}
    end.

finish(Id, _Author, _Amount, paid) ->
    fin_db:transaction(fun(Connection) ->
        {_, _} = fin_db:query(Connection,
            "UPDATE withdrawals SET status = 'paid' WHERE id = $1 AND status = 'requested'",
            [Id]),
        ok
    end);
finish(Id, _Author, _Amount, failed) ->
    fin_db:transaction(fun(Connection) ->
        case fin_db:query(Connection,
                "UPDATE withdrawals SET status = 'failed' "
                "WHERE id = $1 AND status = 'requested'", [Id]) of
            {1, _} ->
                posted = fin_ledger:reverse(Connection, <<"refused:", Id/binary>>,
                    <<"withdrawal:", Id/binary>>),
                ok;
            {0, _} ->
                ok
        end
    end).

find(Id) ->
    [Withdrawal] = select("WHERE id = $1", Id),
    Withdrawal.

select(Where, Value) ->
    fin_db:transaction(fun(Connection) ->
        {_, Rows} = fin_db:query(Connection,
            ["SELECT id, amount_cents, pix_key, status, "
             "(extract(epoch FROM created_at) * 1000)::bigint FROM withdrawals ", Where],
            [Value]),
        [#{id => Id, amountCents => Amount, pixKey => mask(Key), status => Status,
            createdAt => At} || {Id, Amount, Key, Status, At} <- Rows]
    end).

mask(Key) ->
    Characters = unicode:characters_to_list(Key),
    unicode:characters_to_binary(["***", lists:nthtail(length(Characters) - 4, Characters)]).
