-module(mfw_clock).

-export([now/0, now_ms/0]).

-spec now() -> integer().
now() ->
    case application:get_env(mfw_core, clock) of
        {ok, Clock} -> Clock();
        undefined -> erlang:system_time(second)
    end.

-spec now_ms() -> integer().
now_ms() ->
    case application:get_env(mfw_core, clock) of
        {ok, Clock} -> round(Clock() * 1000);
        undefined -> erlang:system_time(millisecond)
    end.
