-module(mfw_admin_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-define(AGES, [<<"Livre">>, <<"12+">>, <<"14+">>, <<"16+">>, <<"18+">>]).
-define(REASON, {text, 1, 500}).
-define(STATEMENT, {text, 1, 4000}).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(indicators, _Request, _Session) ->
    {ok, mfw_indicators:summary()};
handle(settings, _Request, _Session) ->
    {ok, mfw_settings:all()};
handle(change_settings, Request, #{user := Staff}) ->
    Body = mfw_input:body(Request, #{
        <<"reading_heartbeat_seconds">> => {int, 10, 120},
        <<"reading_idle_seconds">> => {int, 60, 900},
        <<"reading_daily_limit_seconds">> => {int, 3600, 86400},
        <<"ad_every_chapters">> => {int, 1, 20}
    }),
    ok = mfw_settings:change(Staff, Body),
    {ok, mfw_settings:all()};
handle(users, Request, _Session) ->
    {ok, mfw_admin:users(Request)};
handle(audit, Request, _Session) ->
    {ok, mfw_admin:audit(Request)};
handle(reports, Request, _Session) ->
    {ok, mfw_admin:reports(Request)};
handle(decide, Request, #{user := Staff}) ->
    Body = mfw_input:body(Request, #{
        <<"decision">> => {enum, [<<"dismiss">>, <<"remove_content">>, <<"suspend_user">>,
            <<"open_case">>]},
        <<"note">> => ?REASON
    }),
    ok = mfw_admin:decide(Staff, binding(report, Request), Body),
    no_content;
handle(cases, _Request, _Session) ->
    {ok, mfw_cases:queue()};
handle(decide_case, Request, #{user := Staff}) ->
    Body = mfw_input:body(Request, #{
        <<"outcome">> => {enum, [<<"upheld">>, <<"rejected">>]},
        <<"rationale">> => ?STATEMENT,
        <<"measures">> => {list, {enum, [<<"remove_book">>, <<"suspend_account">>,
            <<"close_account">>]}, 3}
    }),
    ok = mfw_cases:decide(Staff, binding('case', Request), Body),
    no_content;
handle(decide_appeal, Request, #{user := Staff}) ->
    Body = mfw_input:body(Request, #{
        <<"outcome">> => {enum, [<<"granted">>, <<"denied">>]},
        <<"rationale">> => ?STATEMENT
    }),
    ok = mfw_cases:decide_appeal(Staff, binding('case', Request), Body),
    no_content;
handle(suspend, Request, #{user := Staff}) ->
    #{<<"reason">> := Reason} = mfw_input:body(Request, #{<<"reason">> => ?REASON}),
    ok = mfw_admin:suspend(Staff, account(Request), Reason),
    no_content;
handle(reinstate, Request, #{user := Staff}) ->
    ok = mfw_admin:reinstate(Staff, account(Request)),
    no_content;
handle(grant_role, Request, #{user := #{<<"_id">> := Actor}}) ->
    ok = mfw_admin:grant(Actor, binding(username, Request), binding(role, Request)),
    no_content;
handle(revoke_role, Request, #{user := Staff}) ->
    ok = mfw_admin:revoke(Staff, binding(username, Request), binding(role, Request)),
    no_content;
handle(block, Request, #{user := Staff}) ->
    #{<<"reason">> := Reason} = mfw_input:body(Request, #{<<"reason">> => ?REASON}),
    ok = mfw_admin:block(Staff, binding(slug, Request), Reason),
    no_content;
handle(unblock, Request, #{user := Staff}) ->
    ok = mfw_admin:unblock(Staff, binding(slug, Request)),
    no_content;
handle(revise_age, Request, #{user := Staff}) ->
    #{<<"age">> := Age, <<"reason">> := Reason} = mfw_input:body(Request,
        #{<<"age">> => {enum, ?AGES}, <<"reason">> => ?REASON}),
    ok = mfw_admin:revise_age(Staff, binding(slug, Request), Age, Reason),
    no_content;
handle(add_category, Request, #{user := Staff}) ->
    #{<<"name">> := Name} = mfw_input:body(Request, #{<<"name">> => {text, 2, 40}}),
    ok = mfw_admin:add_category(Staff, Name),
    {created, #{name => Name}};
handle(remove_category, Request, #{user := Staff}) ->
    ok = mfw_admin:remove_category(Staff, binding(name, Request)),
    no_content.

account(Request) ->
    mfw_reply:found(mfw_users:by_username(binding(username, Request))).

binding(Name, Request) ->
    cowboy_req:binding(Name, Request).
