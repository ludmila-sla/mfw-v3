-module(fin_dependency).

-behaviour(gen_server).

-export([start_link/2, status/1, connection/1]).
-export([init/1, handle_continue/2, handle_call/3, handle_cast/2, handle_info/2]).

-export_type([spec/0]).

-define(INTERVAL_MS, 500).
-define(PING_DEADLINE_MS, 1000).
-define(MAX_FAILURES, 3).
-define(CALL_MS, 500).

-type spec() :: #{
    connect := fun(() -> {ok, pid()} | {error, term()}),
    ping := fun((pid()) -> ok | {error, term()})
}.

-type state() :: #{
    name := atom(),
    spec := spec(),
    status := up | down,
    connection := pid() | undefined,
    probe := {pid(), reference(), reference()} | undefined,
    failures := non_neg_integer()
}.

-spec start_link(atom(), spec()) -> gen_server:start_ret().
start_link(Name, Spec) ->
    gen_server:start_link({local, Name}, ?MODULE, {Name, Spec}, []).

-spec status(atom()) -> up | down.
status(Name) ->
    try
        gen_server:call(Name, status, ?CALL_MS)
    catch
        exit:_ -> down
    end.

-spec connection(atom()) -> pid().
connection(Name) ->
    try gen_server:call(Name, connection, ?CALL_MS) of
        {ok, Connection} -> Connection;
        down -> throw(unavailable)
    catch
        exit:_ -> throw(unavailable)
    end.

-spec init({atom(), spec()}) -> {ok, state(), {continue, connect}}.
init({Name, Spec}) ->
    process_flag(trap_exit, true),
    State = #{
        name => Name,
        spec => Spec,
        status => down,
        connection => undefined,
        probe => undefined,
        failures => 0
    },
    {ok, State, {continue, connect}}.

-spec handle_continue(connect, state()) -> {noreply, state()}.
handle_continue(connect, State) ->
    {noreply, connect(State)}.

-spec handle_call(status | connection, gen_server:from(), state()) ->
    {reply, up | down | {ok, pid()}, state()}.
handle_call(connection, _From, #{status := up, connection := Connection} = State) ->
    {reply, {ok, Connection}, State};
handle_call(connection, _From, State) ->
    {reply, down, State};
handle_call(status, _From, #{status := Status} = State) ->
    {reply, Status, State}.

-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_Message, State) ->
    {noreply, State}.

-spec handle_info(term(), state()) -> {noreply, state()}.
handle_info(connect, #{connection := undefined} = State) ->
    {noreply, connect(State)};
handle_info({ping, Connection}, #{connection := Connection, probe := undefined} = State) ->
    {noreply, ping(State)};
handle_info({pong, Pid, Result}, #{probe := {Pid, _, _}} = State) ->
    {noreply, checked(Result, cancel_probe(State))};
handle_info({'DOWN', Monitor, process, Pid, Reason}, #{probe := {Pid, Monitor, _}} = State) ->
    {noreply, checked({error, Reason}, cancel_probe(State))};
handle_info({ping_timeout, Pid}, #{probe := {Pid, _, _}} = State) ->
    {noreply, checked({error, timeout}, cancel_probe(State))};
handle_info({'EXIT', Connection, _Reason}, #{connection := Connection} = State) ->
    {noreply, reconnect_later(down(cancel_probe(State)))};
handle_info(_Message, State) ->
    {noreply, State}.

connect(#{spec := #{connect := Connect}} = State) ->
    Result =
        try
            Connect()
        catch
            Class:Reason -> {error, {Class, Reason}}
        end,
    case Result of
        {ok, Connection} -> ping(State#{connection := Connection, failures := 0});
        {error, _} -> reconnect_later(State)
    end.

ping(#{spec := #{ping := Ping}, connection := Connection} = State) when is_pid(Connection) ->
    Owner = self(),
    {Pid, Monitor} = spawn_monitor(fun() -> Owner ! {pong, self(), Ping(Connection)} end),
    Timer = erlang:send_after(?PING_DEADLINE_MS, Owner, {ping_timeout, Pid}),
    State#{probe := {Pid, Monitor, Timer}}.

cancel_probe(#{probe := undefined} = State) ->
    State;
cancel_probe(#{probe := {Pid, Monitor, Timer}} = State) ->
    true = erlang:demonitor(Monitor, [flush]),
    _ = erlang:cancel_timer(Timer),
    true = exit(Pid, kill),
    State#{probe := undefined}.

checked(ok, #{connection := Connection} = State) ->
    ping_later(Connection),
    up(State#{failures := 0});
checked({error, _}, #{connection := Connection, failures := Failures} = State) when
    Failures + 1 < ?MAX_FAILURES
->
    ping_later(Connection),
    down(State#{failures := Failures + 1});
checked({error, _}, #{connection := Connection} = State) when is_pid(Connection) ->
    true = unlink(Connection),
    true = exit(Connection, kill),
    reconnect_later(down(State)).

up(#{status := down, name := Name} = State) ->
    logger:notice(#{event => dependency_connected, dependency => Name}),
    State#{status := up};
up(State) ->
    State.

down(#{status := up, name := Name} = State) ->
    logger:warning(#{event => dependency_lost, dependency => Name}),
    State#{status := down};
down(State) ->
    State.

ping_later(Connection) ->
    _ = erlang:send_after(?INTERVAL_MS, self(), {ping, Connection}),
    ok.

reconnect_later(State) ->
    _ = erlang:send_after(?INTERVAL_MS, self(), connect),
    State#{connection := undefined}.
