-module(mfw_privacy_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(export, _Request, Session) ->
    {ok, mfw_privacy:export(Session)};
handle(request_deletion, _Request, Session) ->
    {ok, mfw_privacy:request_deletion(Session)};
handle(cancel_deletion, _Request, Session) ->
    ok = mfw_privacy:cancel_deletion(Session),
    no_content.
