-module(fin_db).

-include_lib("epgsql/include/epgsql.hrl").

-export([transaction/1, query/3, script/2, status/0]).

-define(CONNECT_MS, 2000).
-define(DEADLINE_MS, 15000).

-spec transaction(fun((epgsql:connection()) -> Result)) -> Result.
transaction(Fun) ->
    Owner = self(),
    {Pid, Monitor} = spawn_monitor(fun() -> Owner ! {transaction, self(), run(Fun)} end),
    receive
        {transaction, Pid, Outcome} ->
            true = erlang:demonitor(Monitor, [flush]),
            outcome(Outcome);
        {'DOWN', Monitor, process, Pid, _} ->
            throw(unavailable)
    after ?DEADLINE_MS ->
        true = exit(Pid, kill),
        true = erlang:demonitor(Monitor, [flush]),
        throw(unavailable)
    end.

outcome({ok, Result}) ->
    Result;
outcome({raised, Class, Reason, Stack}) ->
    erlang:raise(Class, Reason, Stack).

-spec query(epgsql:connection(), iodata(), [term()]) -> {non_neg_integer(), [tuple()]}.
query(Connection, Sql, Params) ->
    case epgsql:equery(Connection, Sql, Params) of
        {ok, _, Rows} -> {length(Rows), Rows};
        {ok, Count} -> {Count, []};
        {ok, Count, _, Rows} -> {Count, Rows};
        {error, Error} -> failed(Error)
    end.

-spec script(epgsql:connection(), iodata()) -> ok.
script(Connection, Sql) ->
    Results = case epgsql:squery(Connection, Sql) of
        List when is_list(List) -> List;
        Single -> [Single]
    end,
    lists:foreach(fun
        ({error, Error}) -> failed(Error);
        (_) -> ok
    end, Results).

-spec status() -> up | down.
status() ->
    try transaction(fun(Connection) -> query(Connection, "SELECT 1", []) end) of
        _ -> up
    catch
        _:_ -> down
    end.

-spec failed(term()) -> no_return().
failed(#error{code = Code, message = Message}) ->
    error({sql, Code, Message});
failed(_) ->
    throw(unavailable).

run(Fun) ->
    case connect() of
        {ok, Connection} ->
            try
                ok = script(Connection, "BEGIN"),
                Result = Fun(Connection),
                ok = script(Connection, "COMMIT"),
                {ok, Result}
            catch
                Class:Reason:Stack -> {raised, Class, Reason, Stack}
            after
                ok = epgsql:close(Connection)
            end;
        {error, _} ->
            {raised, throw, unavailable, []}
    end.

connect() ->
    #{pg_host := Host, pg_port := Port, pg_database := Database, pg_user := User,
        pg_password := Password} = persistent_term:get(fin_config),
    epgsql:connect(#{host => Host, port => Port, database => Database,
        username => User, password => Password, timeout => ?CONNECT_MS}).
