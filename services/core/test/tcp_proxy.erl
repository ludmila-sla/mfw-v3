-module(tcp_proxy).

-export([start/1, cut/1, stall/1, mute/1, restore/1, stop/1]).

start(Target) ->
    Parent = self(),
    Pid = spawn(fun() -> init(Parent, Target) end),
    receive
        {Pid, Port} -> {Pid, Port}
    end.

cut(Proxy) -> call(Proxy, cut).

stall(Proxy) -> call(Proxy, stall).

mute(Proxy) -> call(Proxy, mute).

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
    loop(#{target => Target, mode => up, peers => #{}, muted => #{}, held => []}).

accept(Listen, Owner) ->
    {ok, Socket} = gen_tcp:accept(Listen),
    ok = gen_tcp:controlling_process(Socket, Owner),
    Owner ! {accepted, Socket},
    accept(Listen, Owner).

loop(#{target := Target, mode := Mode, peers := Peers, muted := Muted, held := Held} = State) ->
    receive
        {accepted, Client} when Mode =:= down ->
            gen_tcp:close(Client),
            loop(State);
        {accepted, Client} ->
            {ok, Server} = gen_tcp:connect({127, 0, 0, 1}, Target, [binary, {active, true}]),
            ok = inet:setopts(Client, [{active, true}]),
            loop(State#{peers := Peers#{Client => Server, Server => Client}});
        {tcp, Socket, _Data} when is_map_key(Socket, Muted) ->
            loop(State);
        {tcp, Socket, Data} when Mode =:= stalled ->
            loop(State#{held := [{Socket, Data} | Held]});
        {tcp, Socket, Data} ->
            forward(Peers, Socket, Data),
            loop(State);
        {tcp_closed, Socket} ->
            case maps:take(Socket, Peers) of
                {Peer, Rest} ->
                    gen_tcp:close(Peer),
                    loop(State#{peers := maps:remove(Peer, Rest)});
                error ->
                    loop(State)
            end;
        {cut, From} ->
            lists:foreach(fun gen_tcp:close/1, maps:keys(Peers)),
            From ! {self(), ok},
            loop(State#{mode := down, peers := #{}, held := []});
        {stall, From} ->
            From ! {self(), ok},
            loop(State#{mode := stalled});
        {mute, From} ->
            From ! {self(), ok},
            loop(State#{muted := maps:merge(Muted, Peers)});
        {restore, From} ->
            lists:foreach(
                fun({Socket, Data}) -> forward(Peers, Socket, Data) end,
                lists:reverse(Held)
            ),
            From ! {self(), ok},
            loop(State#{mode := up, held := []})
    end.

forward(Peers, Socket, Data) ->
    case Peers of
        #{Socket := Peer} -> gen_tcp:send(Peer, Data);
        _ -> ok
    end.
