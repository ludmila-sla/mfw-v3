-module(fin_ledger).

-export([post/3, post/4, reverse/2, reverse/3, balance/1, balance/2]).

-export_type([entry/0]).

-type entry() :: {binary(), integer()}.
-type result() :: posted | duplicate.

-spec post(binary(), binary(), [entry()]) ->
    result() | {error, invalid | conflict | insufficient_funds}.
post(Id, Kind, Entries) ->
    case valid(Entries) of
        true -> guarded(fun(Connection) -> post(Connection, Id, Kind, Entries) end);
        false -> {error, invalid}
    end.

-spec post(epgsql:connection(), binary(), binary(), [entry()]) -> result().
post(Connection, Id, Kind, Entries) ->
    case insert(Connection, Id, Kind, null) of
        posted ->
            ok = lock(Connection, Entries),
            ok = lines(Connection, Id, Entries),
            ok = covered(Connection, Entries),
            posted;
        duplicate ->
            same(Connection, Id, Kind, Entries)
    end.

-spec reverse(binary(), binary()) -> result() | {error, conflict | not_found}.
reverse(Id, Original) ->
    guarded(fun(Connection) -> reverse(Connection, Id, Original) end).

-spec reverse(epgsql:connection(), binary(), binary()) -> result().
reverse(Connection, Id, Original) ->
    Entries = case entries(Connection, Original) of
        [] -> throw({ledger, not_found});
        Found -> Found
    end,
    case fin_db:query(Connection,
            "SELECT id FROM ledger_transactions WHERE reverses = $1", [Original]) of
        {0, []} ->
            case insert(Connection, Id, <<"reversal">>, Original) of
                posted ->
                    ok = lines(Connection, Id, [{Account, -Amount} || {Account, Amount} <- Entries]),
                    posted;
                duplicate ->
                    throw({ledger, conflict})
            end;
        {1, [{Id}]} ->
            duplicate;
        _ ->
            throw({ledger, conflict})
    end.

-spec balance(binary()) -> integer().
balance(Account) ->
    fin_db:transaction(fun(Connection) -> balance(Connection, Account) end).

-spec balance(epgsql:connection(), binary()) -> integer().
balance(Connection, Account) ->
    {1, [{Balance}]} = fin_db:query(Connection,
        "SELECT COALESCE(sum(amount_cents), 0)::bigint FROM ledger_entries WHERE account = $1",
        [Account]),
    Balance.

guarded(Fun) ->
    try
        fin_db:transaction(Fun)
    catch
        throw:{ledger, Reason} -> {error, Reason};
        error:{sql, <<"23505">>, _} -> {error, conflict}
    end.

valid([_, _ | _] = Entries) ->
    lists:all(fun
        ({Account, Amount}) ->
            is_binary(Account) andalso Account =/= <<>> andalso is_integer(Amount)
                andalso Amount =/= 0;
        (_) ->
            false
    end, Entries) andalso lists:sum([Amount || {_, Amount} <- Entries]) =:= 0;
valid(_) ->
    false.

insert(Connection, Id, Kind, Reverses) ->
    case fin_db:query(Connection,
            "INSERT INTO ledger_transactions (id, kind, reverses) VALUES ($1, $2, $3) "
            "ON CONFLICT (id) DO NOTHING", [Id, Kind, Reverses]) of
        {1, _} -> posted;
        {0, _} -> duplicate
    end.

lines(Connection, Id, Entries) ->
    lists:foreach(fun({Account, Amount}) ->
        {1, _} = fin_db:query(Connection,
            "INSERT INTO ledger_entries (transaction_id, account, amount_cents) "
            "VALUES ($1, $2, $3)", [Id, Account, Amount])
    end, Entries).

entries(Connection, Id) ->
    {_, Rows} = fin_db:query(Connection,
        "SELECT account, amount_cents FROM ledger_entries WHERE transaction_id = $1 ORDER BY id",
        [Id]),
    Rows.

same(Connection, Id, Kind, Entries) ->
    {1, [{Stored}]} = fin_db:query(Connection,
        "SELECT kind FROM ledger_transactions WHERE id = $1", [Id]),
    case Stored =:= Kind andalso lists:sort(entries(Connection, Id)) =:= lists:sort(Entries) of
        true -> duplicate;
        false -> throw({ledger, conflict})
    end.

guarded_accounts(Entries) ->
    lists:usort([Account || {<<"author:", _/binary>> = Account, Amount} <- Entries, Amount < 0]).

lock(Connection, Entries) ->
    lists:foreach(fun(Account) ->
        {1, _} = fin_db:query(Connection,
            "SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [Account])
    end, guarded_accounts(Entries)).

covered(Connection, Entries) ->
    case lists:all(fun(Account) -> balance(Connection, Account) >= 0 end,
            guarded_accounts(Entries)) of
        true -> ok;
        false -> throw({ledger, insufficient_funds})
    end.
