-module(case_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([nine_steps/1, deadlines/1, account_closure/1, retention/1]).

-define(DAY, 86400).

all() -> [nine_steps, deadlines, account_closure, retention].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    ok = application:unset_env(mfw_core, clock),
    mfw_test:stop().

nine_steps(_Config) ->
    #{root := Root, mod := Mod, ana := Ana, bia := Bia, slug := Slug, report := Report} = setup(),
    ?assertMatch({400, _}, decide_report(Mod, Report, <<"remove_content">>)),
    ?assertMatch({400, _}, decide_report(Mod, Report, <<"suspend_user">>)),
    {204, _} = decide_report(Mod, Report, <<"open_case">>),
    {200, #{<<"items">> := [#{<<"id">> := Id, <<"status">> := <<"awaiting_response">>,
        <<"responseDueAt">> := _} = Own]}} = mfw_test:get(Ana, "/me/cases"),
    ?assertNot(is_map_key(<<"accused">>, Own)),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Bia, "/me/cases")),
    ?assertMatch({404, _}, statement(Bia, Id, "response")),
    ?assertMatch({409, _}, decide(Mod, Id, <<"upheld">>, [<<"remove_book">>])),
    {204, _} = statement(Ana, Id, "response"),
    ?assertMatch({409, _}, statement(Ana, Id, "response")),
    ?assertMatch({400, _}, decide(Mod, Id, <<"rejected">>, [<<"remove_book">>])),
    {204, _} = decide(Mod, Id, <<"upheld">>, [<<"remove_book">>, <<"suspend_account">>]),
    ?assertMatch({404, _}, mfw_test:get(anonymous, ["/books/", Slug])),
    ?assertMatch({200, #{<<"suspended">> := true}}, mfw_test:get(Ana, "/me")),
    {200, #{<<"items">> := [#{<<"outcome">> := <<"upheld">>, <<"appealDueAt">> := _,
        <<"rationale">> := _}]}} = mfw_test:get(Ana, "/me/cases"),
    {204, _} = statement(Ana, Id, "appeal"),
    ?assertMatch({403, _}, decide_appeal(Mod, Id, <<"granted">>)),
    {200, #{<<"items">> := [#{<<"accused">> := <<"ana">>, <<"priorUpheld">> := 1}]}} =
        mfw_test:get(Root, "/admin/cases"),
    {204, _} = decide_appeal(Root, Id, <<"granted">>),
    ?assertMatch({200, _}, mfw_test:get(anonymous, ["/books/", Slug])),
    ?assertMatch({200, #{<<"suspended">> := false}}, mfw_test:get(Ana, "/me")),
    ?assertMatch({200, #{<<"items">> := [#{<<"outcome">> := <<"rejected">>,
        <<"status">> := <<"closed">>}]}}, mfw_test:get(Ana, "/me/cases")).

deadlines(_Config) ->
    #{mod := Mod, ana := Ana, report := Report} = setup(),
    {204, _} = decide_report(Mod, Report, <<"open_case">>),
    {200, #{<<"items">> := [#{<<"id">> := Id}]}} = mfw_test:get(Ana, "/me/cases"),
    [#{<<"openedAt">> := Opened, <<"responseDueAt">> := Due}] =
        mfw_db:find(<<"cases">>, #{}, #{}),
    ?assertEqual(7 * ?DAY, Due - Opened),
    travel(8 * ?DAY),
    ?assertMatch({409, _}, statement(Ana, Id, "response")),
    {204, _} = decide(Mod, Id, <<"upheld">>, []),
    [#{<<"decidedAt">> := Decided, <<"appealDueAt">> := Appeal}] =
        mfw_db:find(<<"cases">>, #{}, #{}),
    ?assertEqual(10 * ?DAY, Appeal - Decided),
    travel(19 * ?DAY),
    ?assertMatch({409, _}, statement(Ana, Id, "appeal")).

account_closure(_Config) ->
    #{root := Root, mod := Mod, ana := Ana, report := Report} = setup(),
    {ok, _} = mfw_users:set(maps:get(id, Ana), #{<<"phone">> => <<"+5511999990000">>}),
    {204, _} = decide_report(Mod, Report, <<"open_case">>),
    {200, #{<<"items">> := [#{<<"id">> := Id}]}} = mfw_test:get(Ana, "/me/cases"),
    {204, _} = statement(Ana, Id, "response"),
    ?assertMatch({403, _}, decide(Mod, Id, <<"upheld">>, [<<"close_account">>])),
    {204, _} = decide(Root, Id, <<"upheld">>, [<<"close_account">>]),
    ?assert(mfw_bans:banned(phone, <<"+5511999990000">>)),
    ?assertMatch({409, _}, mfw_test:delete(Root, "/admin/users/ana/suspension")),
    Stored = mfw_db:find(<<"bans">>, #{}, #{}),
    ?assertEqual(2, length(Stored)),
    ?assertEqual(nomatch,
        binary:match(term_to_binary(Stored), <<"+5511999990000">>)),
    Nova = mfw_test:user(<<"nova">>, #{<<"status">> => <<"pending">>}),
    ?assertMatch({400, #{<<"fields">> := #{<<"phone">> := _}}},
        mfw_test:post(Nova, "/me/phone", #{phone => <<"+5511999990000">>})),
    travel(731 * ?DAY),
    ok = mfw_jobs:run(),
    ?assertEqual(0, mfw_db:count(<<"bans">>, #{})).

retention(_Config) ->
    #{mod := Mod, ana := Ana, report := Report} = setup(),
    {204, _} = decide_report(Mod, Report, <<"open_case">>),
    {200, #{<<"items">> := [#{<<"id">> := Id}]}} = mfw_test:get(Ana, "/me/cases"),
    {204, _} = statement(Ana, Id, "response"),
    {204, _} = decide(Mod, Id, <<"rejected">>, []),
    travel(179 * ?DAY),
    ok = mfw_jobs:run(),
    ?assertMatch([#{<<"details">> := <<"copia">>}], mfw_db:find(<<"reports">>, #{}, #{})),
    travel(181 * ?DAY),
    ok = mfw_jobs:run(),
    ?assertMatch([#{<<"details">> := <<>>, <<"status">> := <<"escalated">>}],
        mfw_db:find(<<"reports">>, #{}, #{})),
    [Case] = mfw_db:find(<<"cases">>, #{}, #{}),
    ?assertNot(is_map_key(<<"response">>, Case)),
    ?assertNot(is_map_key(<<"allegation">>, Case)).

setup() ->
    Root = staff(<<"root">>, <<"admin">>),
    Mod = staff(<<"modera">>, <<"moderator">>),
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Ana, "/me/books",
        #{title => <<"Obra">>, synopsis => <<"s">>, category => <<"Drama">>, tags => [],
            age => <<"Livre">>, warnings => []}),
    Base = ["/me/books/", Slug, "/chapters"],
    {201, #{<<"id">> := Chapter}} = mfw_test:post(Ana, Base, #{title => <<"Um">>}),
    {200, _} = mfw_test:put(Ana, [Base, "/", Chapter], #{title => <<"Um">>,
        blocks => [#{id => <<"p1">>, text => <<"Texto">>}], version => 0}),
    {200, _} = mfw_test:put(Ana, [Base, "/", Chapter, "/publication"], #{}),
    {200, _} = mfw_test:post(Ana, ["/me/books/", Slug, "/publish"], #{}),
    {201, #{<<"id">> := Report}} = mfw_test:post(Bia, "/reports", #{targetType => <<"book">>,
        targetId => Slug, reason => <<"plagiarism">>, details => <<"copia">>}),
    #{root => Root, mod => Mod, ana => Ana, bia => Bia, slug => Slug, report => Report}.

staff(Username, Role) ->
    User = mfw_test:user(Username),
    ok = mfw_admin:grant(Username, Role),
    User.

travel(Seconds) ->
    At = erlang:system_time(second) + Seconds,
    application:set_env(mfw_core, clock, fun() -> At end).

decide_report(Who, Id, Decision) ->
    mfw_test:post(Who, ["/admin/reports/", Id, "/decision"],
        #{decision => Decision, note => <<"analisado">>}).

statement(Who, Id, Kind) ->
    mfw_test:post(Who, ["/me/cases/", Id, "/", Kind], #{text => <<"minha versao">>}).

decide(Who, Id, Outcome, Measures) ->
    mfw_test:post(Who, ["/admin/cases/", Id, "/decision"],
        #{outcome => Outcome, rationale => <<"fundamento">>, measures => Measures}).

decide_appeal(Who, Id, Outcome) ->
    mfw_test:post(Who, ["/admin/cases/", Id, "/appeal-decision"],
        #{outcome => Outcome, rationale => <<"fundamento">>}).
