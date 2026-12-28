-module(mfw_mongo).

-export([spec/1, writable/1]).

-define(CONNECT_MS, 1000).

-spec spec(mfw_config:config()) -> mfw_dependency:spec().
spec(#{mongo_host := Host, mongo_port := Port, mongo_database := Database}) ->
    Options = [
        {host, Host},
        {port, Port},
        {database, Database},
        {timeout, ?CONNECT_MS},
        {use_legacy_protocol, false}
    ],
    #{
        connect => fun() -> mc_worker_api:connect(Options) end,
        ping => fun ping/1
    }.

ping(Connection) ->
    try
        writable(mc_worker_api:command(Connection, {<<"hello">>, 1}))
    catch
        Class:Reason -> {error, {Class, Reason}}
    end.

-spec writable(term()) -> ok | {error, not_writable_primary}.
writable({true, #{<<"isWritablePrimary">> := true}}) -> ok;
writable(_Reply) -> {error, not_writable_primary}.
