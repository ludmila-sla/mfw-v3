-module(tcp_proxy).

-export([start/1, cut/1, restore/1, stop/1]).

start(Target) ->
    Parent = self(),
    Pid = spawn(fun() -> init(Parent, Target) end),
    receive
        {Pid, Port} -> {Pid, Port}
    end.

cut(Proxy) -> call(Proxy, cut).

restore(Proxy) -> call(Proxy, restore).

stop(Proxy) ->
    exit(Proxy, kill),
    ok.

call(Proxy, Message) ->
    Proxy ! {Message, self()},
    receive
        {Proxy, ok} -> ok
    end.

init(Parent, Target) ->
    {ok, Listen} = gen_tcp:listen(0, [binary, {active, false}, {ip, {127, 0, 0, 1}}]),
    {ok, Port} = inet:port(Listen),
    Owner = self(),
    spawn_link(fun() -> accept(Listen, Owner) end),
    Parent ! {self(), Port},
    loop(Target, up, #{}).

accept(Listen, Owner) ->
    {ok, Socket} = gen_tcp:accept(Listen),
    ok = gen_tcp:controlling_process(Socket, Owner),
    Owner ! {accepted, Socket},
    accept(Listen, Owner).

loop(Target, State, Peers) ->
    receive
        {accepted, Client} when State =:= up ->
            {ok, Server} = gen_tcp:connect({127, 0, 0, 1}, Target, [binary, {active, true}]),
            ok = inet:setopts(Client, [{active, true}]),
            loop(Target, State, Peers#{Client => Server, Server => Client});
        {accepted, Client} ->
            gen_tcp:close(Client),
            loop(Target, State, Peers);
        {tcp, Socket, Data} ->
            case Peers of
                #{Socket := Peer} -> gen_tcp:send(Peer, Data);
                _ -> ok
            end,
            loop(Target, State, Peers);
        {tcp_closed, Socket} ->
            case maps:take(Socket, Peers) of
                {Peer, Rest} ->
                    gen_tcp:close(Peer),
                    loop(Target, State, maps:remove(Peer, Rest));
                error ->
                    loop(Target, State, Peers)
            end;
        {cut, From} ->
            lists:foreach(fun gen_tcp:close/1, maps:keys(Peers)),
            From ! {self(), ok},
            loop(Target, down, #{});
        {restore, From} ->
            From ! {self(), ok},
            loop(Target, up, Peers)
    end.
