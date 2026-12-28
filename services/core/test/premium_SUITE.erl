-module(premium_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([entitlement/1]).

all() ->
    [entitlement].

init_per_suite(Config) ->
    true = os:putenv("MFW_MONGO_DATABASE", "mfw_test_premium"),
    ok = mfw_test:start(),
    Config.

end_per_suite(_Config) ->
    ok = mfw_test:stop(),
    true = os:unsetenv("MFW_MONGO_DATABASE"),
    ok.

entitlement(_Config) ->
    #{id := Id} = Reader = mfw_test:user(<<"premiumreader">>),
    Until = mfw_clock:now_ms() + 60000,
    ok = mfw_premium:handle(updated(Id, Until, 2)),
    ?assertMatch({200, #{<<"premiumUntil">> := Until}}, mfw_test:get(Reader, "/me")),
    ok = mfw_premium:handle(updated(Id, null, 1)),
    ?assertMatch({200, #{<<"premiumUntil">> := Until}}, mfw_test:get(Reader, "/me")),
    ok = mfw_premium:handle(updated(Id, null, 3)),
    ?assertMatch({200, #{<<"premiumUntil">> := null}}, mfw_test:get(Reader, "/me")),
    ok = mfw_premium:handle(updated(Id, mfw_clock:now_ms() - 1, 4)),
    ?assertMatch({200, #{<<"premiumUntil">> := null}}, mfw_test:get(Reader, "/me")).

updated(Id, Until, Version) ->
    #{<<"type">> => <<"subscription.updated">>, <<"data">> =>
        #{<<"userId">> => Id, <<"premiumUntil">> => Until, <<"version">> => Version}}.
