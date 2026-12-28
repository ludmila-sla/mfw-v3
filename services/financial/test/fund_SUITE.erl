-module(fund_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([rounding/1, not_configured/1, monthly_close/1, zero_time/1, release/1,
    withdrawal/1, access/1]).

all() ->
    [rounding, not_configured, monthly_close, zero_time, release, withdrawal, access].

init_per_suite(Config) ->
    true = os:putenv("MFW_PAYMENT_PROVIDER", "fake"),
    ok = fin_test:start("mfw_financial_test_fund", <<"mfw_test_fund">>),
    ok = application:set_env(mfw_financial, clock,
        fun() -> erlang:system_time(second) + 40 * 86400 end),
    ok = application:set_env(mfw_financial, authenticator, fun
        (<<"Bearer ", User/binary>>) ->
            {ok, #{<<"id">> => User, <<"status">> => <<"active">>, <<"suspended">> => false,
                <<"adultEligible">> => User =/= <<"minor">>,
                <<"roles">> => [<<"reader">>] ++ [<<"admin">> || User =:= <<"boss">>]}}
    end),
    Config.

end_per_suite(_Config) ->
    ok = application:unset_env(mfw_financial, clock),
    ok = application:unset_env(mfw_financial, authenticator),
    true = os:unsetenv("MFW_PAYMENT_PROVIDER"),
    ok = fin_test:stop("mfw_financial_test_fund", <<"mfw_test_fund">>).

rounding(_Config) ->
    ?assertEqual([{<<"a">>, 34}, {<<"b">>, 33}, {<<"c">>, 33}],
        fin_fund:split(100, [{<<"c">>, 1}, {<<"a">>, 1}, {<<"b">>, 1}])),
    ?assertEqual([], fin_fund:split(100, [])),
    [?assertEqual(Fund, lists:sum([V || {_, V} <- fin_fund:split(Fund,
        [{<<"a">>, 7}, {<<"b">>, 11}, {<<"c">>, 13}])])) || Fund <- lists:seq(0, 200)].

not_configured(_Config) ->
    ?assertEqual({error, unavailable}, fin_fund:close(month(), 1000)).

monthly_close(_Config) ->
    Config = persistent_term:get(fin_config),
    ok = persistent_term:put(fin_config,
        Config#{fund_subscription_bps := 5000, fund_ad_bps := 1000}),
    posted = fin_ledger:post(<<"payment:x">>, <<"subscription">>,
        [{<<"cash">>, -2001}, {<<"revenue:subscriptions">>, 2001}]),
    ok = credit(<<"c1">>, <<"ana">>, 2000),
    ok = credit(<<"c2">>, <<"bia">>, 1000),
    {ok, Period} = fin_fund:close(month(), 5000),
    ?assertMatch(#{fundCents := 1500, subscriptionRevenueCents := 2001,
        milliseconds := 3000, released := false}, Period),
    ?assertEqual({ok, Period}, fin_fund:close(month(), 5000)),
    ?assertEqual({error, conflict}, fin_fund:close(month(), 6000)),
    ?assertEqual({error, validation_failed}, fin_fund:close(<<"2999-01">>, 0)),
    ?assertEqual(1000, fin_ledger:balance(<<"pending:ana">>)),
    ?assertEqual(500, fin_ledger:balance(<<"pending:bia">>)),
    ?assertEqual(0, fin_ledger:balance(<<"author:ana">>)),
    ?assertEqual(4500, fin_ledger:balance(<<"revenue:ads">>)),
    ?assertEqual(1001, fin_ledger:balance(<<"revenue:subscriptions">>)).

zero_time(_Config) ->
    {ok, Period} = fin_fund:close(<<"2020-01">>, 900),
    ?assertMatch(#{fundCents := 90, milliseconds := 0}, Period),
    ?assertEqual(ok, fin_fund:release(<<"2020-01">>)).

release(_Config) ->
    ?assertEqual({error, not_found}, fin_fund:release(<<"2019-01">>)),
    ?assertEqual(ok, fin_fund:release(month())),
    ?assertEqual(ok, fin_fund:release(month())),
    ?assertEqual(1000, fin_ledger:balance(<<"author:ana">>)),
    ?assertEqual(0, fin_ledger:balance(<<"pending:ana">>)).

withdrawal(_Config) ->
    Key = <<"ana@example.com">>,
    ?assertMatch({201, #{<<"status">> := <<"paid">>, <<"pixKey">> := <<"***.com">>}},
        withdraw("ana", <<"request-1">>, 400, Key)),
    ?assertMatch({201, #{<<"status">> := <<"paid">>}}, withdraw("ana", <<"request-1">>, 400, Key)),
    ?assertMatch({409, _}, withdraw("ana", <<"request-1">>, 1, Key)),
    ?assertMatch({409, _}, withdraw("ana", <<"request-2">>, 601, Key)),
    ?assertMatch({201, #{<<"status">> := <<"failed">>}},
        withdraw("ana", <<"request-3">>, 600, <<"recusar@example.com">>)),
    ?assertEqual(600, fin_ledger:balance(<<"author:ana">>)),
    ?assertMatch({400, _}, withdraw("ana", <<"request-4">>, -1, Key)),
    ?assertMatch({403, _}, withdraw("minor", <<"request-5">>, 1, Key)),
    ?assertMatch({200, #{<<"items">> := [_, _]}}, get("ana", "/v1/withdrawals")),
    ?assertMatch({200, #{<<"items">> := []}}, get("bia", "/v1/withdrawals")).

access(_Config) ->
    ?assertMatch({200, #{<<"availableCents">> := 600, <<"periods">> := [_]}},
        get("ana", "/v1/earnings")),
    ?assertMatch({200, #{<<"availableCents">> := 500}}, get("bia", "/v1/earnings")),
    ?assertMatch({403, _}, get("ana", "/v1/admin/periods")),
    ?assertMatch({200, #{<<"items">> := [_, _]}}, get("boss", "/v1/admin/periods")).

month() ->
    {{Year, Month, _}, _} = calendar:system_time_to_universal_time(
        erlang:system_time(second) - 3 * 3600, second),
    iolist_to_binary(io_lib:format("~4..0b-~2..0b", [Year, Month])).

credit(Id, Author, Milliseconds) ->
    At = list_to_binary(calendar:system_time_to_rfc3339(erlang:system_time(second),
        [{offset, "Z"}])),
    processed = fin_events:handle(#{<<"id">> => Id, <<"type">> => <<"reading.credited">>,
        <<"occurredAt">> => At, <<"data">> => #{<<"userId">> => <<"u">>, <<"bookId">> => <<"b">>,
            <<"chapterId">> => <<"c">>, <<"authorId">> => Author,
            <<"milliseconds">> => Milliseconds}}),
    ok.

url(Path) ->
    "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(fin_http)) ++ Path.

headers(User) ->
    [{"authorization", "Bearer " ++ User}].

get(User, Path) ->
    result(httpc:request(get, {url(Path), headers(User)}, [], [{body_format, binary}])).

withdraw(User, Id, Amount, Key) ->
    Body = iolist_to_binary(json:encode(#{requestId => Id, amountCents => Amount,
        pixKey => Key})),
    result(httpc:request(post, {url("/v1/withdrawals"), headers(User), "application/json", Body},
        [], [{body_format, binary}])).

result({ok, {{_, Status, _}, _, Body}}) ->
    {Status, json:decode(Body)}.
