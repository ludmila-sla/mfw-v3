-module(ledger_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([posting/1, immutable/1, reversal/1, overdraft/1, concurrent_duplicate/1, rollback/1]).

all() ->
    [posting, immutable, reversal, overdraft, concurrent_duplicate, rollback].

init_per_suite(Config) ->
    ok = fin_test:start("mfw_financial_test_ledger", <<"mfw_test_ledger">>),
    Config.

end_per_suite(_Config) ->
    ok = fin_test:stop("mfw_financial_test_ledger", <<"mfw_test_ledger">>).

posting(_Config) ->
    Entries = [{<<"cash">>, -500}, {<<"author:one">>, 500}],
    ?assertEqual(posted, fin_ledger:post(<<"p1">>, <<"test">>, Entries)),
    ?assertEqual(duplicate, fin_ledger:post(<<"p1">>, <<"test">>, Entries)),
    ?assertEqual({error, conflict},
        fin_ledger:post(<<"p1">>, <<"test">>, [{<<"cash">>, -1}, {<<"author:one">>, 1}])),
    ?assertEqual({error, invalid},
        fin_ledger:post(<<"p2">>, <<"test">>, [{<<"cash">>, -500}, {<<"author:one">>, 499}])),
    ?assertEqual({error, invalid},
        fin_ledger:post(<<"p2">>, <<"test">>, [{<<"cash">>, -1.5}, {<<"author:one">>, 1.5}])),
    ?assertEqual(500, fin_ledger:balance(<<"author:one">>)),
    ?assertEqual(-500, fin_ledger:balance(<<"cash">>)).

immutable(_Config) ->
    Statements = [
        "UPDATE ledger_entries SET amount_cents = 1",
        "DELETE FROM ledger_entries",
        "UPDATE ledger_transactions SET kind = 'x'",
        "DELETE FROM ledger_transactions",
        "TRUNCATE ledger_entries",
        "INSERT INTO ledger_entries (transaction_id, account, amount_cents) "
        "VALUES ('p1', 'cash', 1)"
    ],
    [?assertError({sql, <<"23001">>, _}, fin_test:sql(Sql)) || Sql <- Statements],
    ?assertError({sql, <<"23514">>, _},
        fin_test:sql("INSERT INTO ledger_transactions (id, kind) VALUES ('raw', 'test')")),
    ?assertEqual(500, fin_ledger:balance(<<"author:one">>)).

reversal(_Config) ->
    ?assertEqual(posted, fin_ledger:reverse(<<"r1">>, <<"p1">>)),
    ?assertEqual(duplicate, fin_ledger:reverse(<<"r1">>, <<"p1">>)),
    ?assertEqual({error, conflict}, fin_ledger:reverse(<<"r2">>, <<"p1">>)),
    ?assertEqual({error, not_found}, fin_ledger:reverse(<<"r3">>, <<"missing">>)),
    ?assertEqual(0, fin_ledger:balance(<<"author:one">>)).

overdraft(_Config) ->
    posted = fin_ledger:post(<<"o0">>, <<"test">>, [{<<"cash">>, -100}, {<<"author:two">>, 100}]),
    Results = parallel(10, fun(N) ->
        fin_ledger:post(<<"o", (integer_to_binary(N))/binary>>, <<"withdrawal">>,
            [{<<"author:two">>, -40}, {<<"payout">>, 40}])
    end),
    ?assertEqual(2, length([ok || posted <- Results])),
    ?assertEqual(8, length([ok || {error, insufficient_funds} <- Results])),
    ?assertEqual(20, fin_ledger:balance(<<"author:two">>)).

concurrent_duplicate(_Config) ->
    Results = parallel(8, fun(_) ->
        fin_ledger:post(<<"same">>, <<"test">>, [{<<"cash">>, -7}, {<<"author:three">>, 7}])
    end),
    ?assertEqual(1, length([ok || posted <- Results])),
    ?assertEqual(7, length([ok || duplicate <- Results])),
    ?assertEqual(7, fin_ledger:balance(<<"author:three">>)).

rollback(_Config) ->
    {ok, Sql} = file:read_file(filename:join([code:priv_dir(mfw_financial), "rollback",
        "002_ledger.sql"])),
    ok = fin_db:transaction(fun(C) -> fin_db:script(C, Sql) end),
    ?assertEqual([<<"002_ledger.sql">>], fin_migrations:run()),
    ?assertEqual(0, fin_ledger:balance(<<"author:one">>)).

parallel(Count, Fun) ->
    Owner = self(),
    Pids = [spawn_link(fun() -> Owner ! {self(), Fun(N)} end) || N <- lists:seq(1, Count)],
    [receive {Pid, Result} -> Result end || Pid <- Pids].
