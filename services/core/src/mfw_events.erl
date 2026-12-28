-module(mfw_events).

-export([handle/1]).

-spec handle(map()) -> ok.
handle(Event) ->
    ok = mfw_premium:handle(Event),
    ok = mfw_feed:handle(Event),
    mfw_notifications:handle(Event).
