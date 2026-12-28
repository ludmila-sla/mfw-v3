-module(mfw_report_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-define(REASONS, [<<"spam">>, <<"harassment">>, <<"hate">>, <<"sexual">>, <<"violence">>,
    <<"plagiarism">>, <<"illegal">>, <<"other">>]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(report, Request, Session) ->
    Spec = #{
        <<"targetType">> => {enum, [<<"comment">>, <<"book">>, <<"profile">>]},
        <<"targetId">> => {string, 200},
        <<"reason">> => {enum, ?REASONS},
        <<"details">> => {optional, {text, 0, 1000}},
        <<"attachments">> => {optional, {list, {string, 64}, 3}}
    },
    {created, mfw_reports:create(Session, mfw_input:body(Request, Spec))}.
