-module(mfw_redis).

-export([spec/1, q/1]).

-define(TIMEOUT_MS, 1000).

-spec q([term()]) -> term().
q(Command) ->
    Client = mfw_dependency:connection(?MODULE),
    try eredis:q(Client, Command, ?TIMEOUT_MS) of
        {ok, Reply} -> Reply;
        {error, Reason} -> error({redis, Reason})
    catch
        exit:_ -> throw(unavailable)
    end.

-spec spec(mfw_config:config()) -> mfw_dependency:spec().
spec(#{redis_host := Host, redis_port := Port}) ->
    Options = [{host, Host}, {port, Port}, {connect_timeout, ?TIMEOUT_MS}],
    #{
        connect => fun() -> eredis:start_link(Options) end,
        ping => fun ping/1
    }.

ping(Client) ->
    try eredis:q(Client, ["PING"], ?TIMEOUT_MS) of
        {ok, <<"PONG">>} -> ok;
        Other -> {error, Other}
    catch
        Class:Reason -> {error, {Class, Reason}}
    end.
