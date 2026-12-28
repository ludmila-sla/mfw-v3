-module(fin_test).

-include_lib("amqp_client/include/amqp_client.hrl").

-export([start/2, stop/2, sql/1, wait_until/1]).

start(Database, Prefix) ->
    ok = admin("DROP DATABASE IF EXISTS " ++ Database ++ " WITH (FORCE)"),
    ok = admin("CREATE DATABASE " ++ Database),
    true = os:putenv("MFW_PG_DATABASE", Database),
    true = os:putenv("MFW_EVENTS_PREFIX", binary_to_list(Prefix)),
    true = os:putenv("MFW_FINANCIAL_HTTP_PORT", "0"),
    {ok, _} = application:ensure_all_started(mfw_financial),
    {ok, _} = application:ensure_all_started(inets),
    wait_until(fun() -> fin_consumer:status() =:= up end).

stop(Database, Prefix) ->
    ok = application:stop(mfw_financial),
    {ok, Connection} = amqp_connection:start(#amqp_params_network{port = 5673}),
    {ok, Channel} = amqp_connection:open_channel(Connection),
    ok = fin_broker:remove(Channel, fin_broker:names(Prefix)),
    ok = amqp_connection:close(Connection),
    admin("DROP DATABASE " ++ Database ++ " WITH (FORCE)").

sql(Sql) ->
    {_, Rows} = fin_db:transaction(fun(C) -> fin_db:query(C, Sql, []) end),
    Rows.

wait_until(Fun) ->
    wait_until(Fun, 100).

wait_until(Fun, Attempts) ->
    case Fun() of
        true -> ok;
        false when Attempts > 0 ->
            timer:sleep(100),
            wait_until(Fun, Attempts - 1)
    end.

admin(Sql) ->
    {ok, Connection} = epgsql:connect(#{host => "127.0.0.1", port => 5433,
        username => "postgres", password => "", database => "postgres"}),
    {ok, _, _} = epgsql:squery(Connection, Sql),
    epgsql:close(Connection).
