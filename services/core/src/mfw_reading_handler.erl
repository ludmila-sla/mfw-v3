-module(mfw_reading_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(start_reading, Request, Session) ->
    #{<<"slug">> := Slug, <<"chapterId">> := ChapterId} = mfw_input:body(Request,
        #{<<"slug">> => {string, 200}, <<"chapterId">> => {string, 64}}),
    {created, mfw_reading:start(Session, Slug, ChapterId)};
handle(book_stats, Request, Session) ->
    {ok, mfw_reading:stats(Session, cowboy_req:binding(slug, Request))};
handle(heartbeat, Request, Session) ->
    Input = mfw_input:body(Request, #{<<"sessionId">> => {string, 64},
        <<"seq">> => {int, 1, 1000000}, <<"visible">> => boolean,
        <<"idleSeconds">> => {int, 0, 86400}}),
    {ok, mfw_reading:beat(Session, Input)}.
