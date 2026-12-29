-module(mfw_offline_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-define(MAX_SYNC_BODY, 65536).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(devices, _Request, Session) ->
    {ok, mfw_offline:devices(Session)};
handle(authorize, Request, Session) ->
    #{<<"name">> := Name} = mfw_input:body(Request, #{<<"name">> => {text, 1, 60}}),
    {ok, mfw_offline:authorize(Session, cowboy_req:binding(device, Request), Name)};
handle(remove, Request, Session) ->
    ok = mfw_offline:remove(Session, cowboy_req:binding(device, Request)),
    no_content;
handle(sync, Request, Session) ->
    Time = {int, 0, 9999999999999},
    Event = {object, #{
        <<"eventId">> => {pattern, "^[A-Za-z0-9_-]{8,64}$", 64},
        <<"slug">> => {string, 200},
        <<"chapterId">> => {string, 64},
        <<"startedAt">> => Time,
        <<"endedAt">> => Time,
        <<"activeSeconds">> => {int, 0, 14400}}},
    #{<<"deviceId">> := Device, <<"events">> := Events} = mfw_input:body(Request,
        #{<<"deviceId">> => {string, 64}, <<"events">> => {list, Event, 50}}, ?MAX_SYNC_BODY),
    {ok, mfw_offline:sync(Session, Device, Events)}.
