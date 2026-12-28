-module(drivers_SUITE).

-include_lib("common_test/include/ct.hrl").
-include_lib("mongodb/include/mongo_protocol.hrl").
-include_lib("stdlib/include/assert.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1, init_per_testcase/2, end_per_testcase/2]).
-export([
    http_request/1,
    mongo_crud/1,
    mongo_commit/1,
    mongo_read_own_writes/1,
    mongo_abort/1,
    mongo_write_error_aborts/1,
    mongo_write_conflict/1,
    mongo_reconnect/1,
    mongo_commit_lost/1,
    mongo_commit_write_concern_error/1,
    mongo_caught_failure_aborts/1,
    redis_crud_and_transaction/1,
    redis_reconnect/1,
    postgres_crud_and_transaction/1,
    postgres_reconnect/1,
    amqp_publish_consume/1,
    amqp_reconnect/1
]).

-export([init/2]).

-define(MONGO, 27018).
-define(REDIS, 6380).
-define(POSTGRES, 5433).
-define(AMQP, 5673).
-define(DB, <<"mfw_spike">>).

all() ->
    [
        http_request,
        mongo_crud,
        mongo_commit,
        mongo_read_own_writes,
        mongo_abort,
        mongo_write_error_aborts,
        mongo_write_conflict,
        mongo_reconnect,
        mongo_commit_lost,
        mongo_commit_write_concern_error,
        mongo_caught_failure_aborts,
        redis_crud_and_transaction,
        redis_reconnect,
        postgres_crud_and_transaction,
        postgres_reconnect,
        amqp_publish_consume,
        amqp_reconnect
    ].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(spike_drivers),
    {ok, _} = application:ensure_all_started(inets),
    Config.

end_per_suite(_Config) ->
    Conn = mongo(?MONGO),
    mc_worker_api:command(Conn, {<<"dropDatabase">>, 1}),
    mc_worker_api:disconnect(Conn),
    ok.

init_per_testcase(Case, Config) ->
    process_flag(trap_exit, true),
    [{collection, atom_to_binary(Case)} | Config].

end_per_testcase(_Case, _Config) ->
    ok.

init(Request, State) ->
    {ok, cowboy_req:reply(200, #{<<"content-type">> => <<"text/plain">>}, <<"ok">>, Request), State}.

http_request(_Config) ->
    Dispatch = cowboy_router:compile([{'_', [{"/health", ?MODULE, []}]}]),
    {ok, _} = cowboy:start_clear(spike, [{ip, {127, 0, 0, 1}}, {port, 0}], #{env => #{dispatch => Dispatch}}),
    Url = "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(spike)) ++ "/health",
    ?assertMatch({ok, {{_, 200, _}, _, "ok"}}, httpc:request(Url)),
    ok = cowboy:stop_listener(spike).

mongo_crud(Config) ->
    Coll = ?config(collection, Config),
    Conn = fresh_collection(Coll),
    mc_worker_api:insert(Conn, Coll, #{<<"_id">> => 1, <<"title">> => <<"a">>}),
    ?assertMatch(#{<<"title">> := <<"a">>}, mc_worker_api:find_one(Conn, Coll, #{<<"_id">> => 1})),
    mc_worker_api:update(Conn, Coll, #{<<"_id">> => 1}, #{<<"$set">> => #{<<"title">> => <<"b">>}}),
    ?assertMatch(#{<<"title">> := <<"b">>}, mc_worker_api:find_one(Conn, Coll, #{<<"_id">> => 1})),
    mc_worker_api:delete(Conn, Coll, #{<<"_id">> => 1}),
    ?assertEqual(0, count(Conn, Coll)).

mongo_commit(Config) ->
    Coll = ?config(collection, Config),
    Outbox = <<Coll/binary, "_outbox">>,
    Conn = fresh_collection(Coll),
    fresh_collection(Outbox),
    Other = mongo(?MONGO),
    {ok, _} = mongo_tx:transaction(Conn, fun(Run) ->
        Run(insert(Coll, 1)),
        ?assertEqual(0, count(Other, Coll)),
        Run(insert(Outbox, 1))
    end),
    ?assertEqual({1, 1}, {count(Other, Coll), count(Other, Outbox)}).

mongo_read_own_writes(Config) ->
    Coll = ?config(collection, Config),
    Conn = fresh_collection(Coll),
    {ok, Reply} = mongo_tx:transaction(Conn, fun(Run) ->
        Run(insert(Coll, 1)),
        Run({<<"find">>, Coll, <<"filter">>, {}, <<"singleBatch">>, true})
    end),
    ?assertMatch(#{<<"cursor">> := #{<<"firstBatch">> := [#{<<"_id">> := 1}]}}, Reply).

mongo_abort(Config) ->
    Coll = ?config(collection, Config),
    Conn = fresh_collection(Coll),
    ?assertMatch(
        {error, {error, boom}},
        mongo_tx:transaction(Conn, fun(Run) ->
            Run(insert(Coll, 1)),
            error(boom)
        end)
    ),
    ?assertEqual(0, count(Conn, Coll)).

mongo_write_error_aborts(Config) ->
    Coll = ?config(collection, Config),
    Conn = fresh_collection(Coll),
    mc_worker_api:insert(Conn, Coll, #{<<"_id">> => 1}),
    ?assertMatch(
        {error, {error, {write_errors, _}}},
        mongo_tx:transaction(Conn, fun(Run) ->
            Run(insert(Coll, 2)),
            Run(insert(Coll, 1))
        end)
    ),
    ?assertEqual(1, count(Conn, Coll)).

mongo_write_conflict(Config) ->
    Coll = ?config(collection, Config),
    First = fresh_collection(Coll),
    Second = mongo(?MONGO),
    mc_worker_api:insert(First, Coll, #{<<"_id">> => 1, <<"n">> => 0}),
    Increment =
        {<<"update">>, Coll, <<"updates">>,
            [{<<"q">>, {<<"_id">>, 1}, <<"u">>, {<<"$inc">>, {<<"n">>, 1}}}]},
    {ok, Loser} = mongo_tx:transaction(First, fun(Run) ->
        Run(Increment),
        mongo_tx:transaction(Second, fun(Other) -> Other(Increment) end)
    end),
    {error, {error, {error, {op_msg_response, Reply}}}} = Loser,
    ?assertMatch(#{<<"codeName">> := <<"WriteConflict">>}, Reply),
    ?assert(lists:member(<<"TransientTransactionError">>, maps:get(<<"errorLabels">>, Reply))),
    ?assertMatch(#{<<"n">> := 1}, mc_worker_api:find_one(First, Coll, #{<<"_id">> => 1})).

mongo_reconnect(Config) ->
    Coll = ?config(collection, Config),
    Direct = fresh_collection(Coll),
    {Proxy, Port} = tcp_proxy:start(?MONGO),
    Conn = mongo(Port),
    Monitor = monitor(process, Conn),
    Result = mongo_tx:transaction(Conn, fun(Run) ->
        Run(insert(Coll, 1)),
        tcp_proxy:cut(Proxy),
        Run(insert(Coll, 2))
    end),
    ?assertMatch({error, _}, Result),
    await_down(Monitor),
    ?assertEqual(0, count(Direct, Coll)),
    tcp_proxy:restore(Proxy),
    Again = mongo(Port),
    ?assertMatch({ok, _}, mongo_tx:transaction(Again, fun(Run) -> Run(insert(Coll, 3)) end)),
    ?assertEqual(1, count(Direct, Coll)),
    tcp_proxy:stop(Proxy).

mongo_commit_lost(Config) ->
    Coll = ?config(collection, Config),
    Direct = fresh_collection(Coll),
    {Proxy, Port} = tcp_proxy:start(?MONGO),
    Conn = mongo(Port),
    Monitor = monitor(process, Conn),
    Result = mongo_tx:transaction(Conn, fun(Run) ->
        Run(insert(Coll, 1)),
        tcp_proxy:cut(Proxy),
        await_down(Monitor)
    end),
    ?assertMatch({error, {commit_unknown, _}}, Result),
    ?assertEqual(0, count(Direct, Coll)),
    tcp_proxy:stop(Proxy).

mongo_commit_write_concern_error(Config) ->
    Coll = ?config(collection, Config),
    Server = spawn_link(fun write_concern_failing_server/0),
    Result = mongo_tx:transaction(Server, fun(Run) -> Run(insert(Coll, 1)) end),
    ?assertMatch({error, {commit_unknown, {error, {write_concern, #{<<"code">> := 64}}}}}, Result).

mongo_caught_failure_aborts(Config) ->
    Coll = ?config(collection, Config),
    Conn = fresh_collection(Coll),
    mc_worker_api:insert(Conn, Coll, #{<<"_id">> => 1}),
    Result = mongo_tx:transaction(Conn, fun(Run) ->
        Run(insert(Coll, 2)),
        try
            Run(insert(Coll, 1))
        catch
            error:_ -> duplicate_ignored
        end
    end),
    ?assertEqual({error, {aborted, command_failed}}, Result),
    ?assertEqual(1, count(Conn, Coll)).

write_concern_failing_server() ->
    receive
        {'$gen_call', From, #op_msg_command{command_doc = Command}} ->
            Reply =
                case lists:keymember(<<"commitTransaction">>, 1, Command) of
                    true -> #{<<"ok">> => 1.0, <<"writeConcernError">> => #{<<"code">> => 64}};
                    false -> #{<<"ok">> => 1.0}
                end,
            gen_server:reply(From, #op_msg_response{response_doc = Reply}),
            write_concern_failing_server()
    end.

redis_crud_and_transaction(_Config) ->
    {ok, Client} = eredis:start_link("127.0.0.1", ?REDIS),
    ?assertEqual({ok, <<"OK">>}, eredis:q(Client, ["SET", "mfw:spike", "1", "EX", "30"])),
    ?assertEqual({ok, <<"1">>}, eredis:q(Client, ["GET", "mfw:spike"])),
    Replies = eredis:qp(Client, [["MULTI"], ["INCR", "mfw:spike"], ["INCR", "mfw:spike"], ["EXEC"]]),
    ?assertEqual({ok, [<<"2">>, <<"3">>]}, lists:last(Replies)),
    ?assertEqual({ok, <<"1">>}, eredis:q(Client, ["DEL", "mfw:spike"])),
    eredis:stop(Client).

redis_reconnect(_Config) ->
    {Proxy, Port} = tcp_proxy:start(?REDIS),
    {ok, Client} = eredis:start_link("127.0.0.1", Port, [{reconnect_sleep, 50}]),
    ?assertEqual({ok, <<"PONG">>}, eredis:q(Client, ["PING"])),
    tcp_proxy:cut(Proxy),
    timer:sleep(100),
    ?assertMatch({error, _}, eredis:q(Client, ["PING"])),
    tcp_proxy:restore(Proxy),
    ?assertEqual(ok, eventually(fun() -> eredis:q(Client, ["PING"]) =:= {ok, <<"PONG">>} end)),
    eredis:stop(Client),
    tcp_proxy:stop(Proxy).

postgres_crud_and_transaction(_Config) ->
    {ok, Conn} = postgres(?POSTGRES),
    {ok, _, _} = epgsql:squery(Conn, "create temporary table spike (id int primary key, cents bigint)"),
    ?assertEqual({ok, 1}, epgsql:equery(Conn, "insert into spike values ($1, $2)", [1, 10])),
    ?assertEqual({ok, 1}, epgsql:equery(Conn, "update spike set cents = $1 where id = $2", [20, 1])),
    Rollback = epgsql:with_transaction(Conn, fun(C) ->
        {ok, 1} = epgsql:equery(C, "insert into spike values ($1, $2)", [2, 1]),
        error(boom)
    end, [{reraise, false}]),
    ?assertMatch({rollback, _}, Rollback),
    ?assertMatch({ok, _, [{1, 20}]}, epgsql:equery(Conn, "select id, cents from spike", [])),
    ?assertEqual({ok, 1}, epgsql:equery(Conn, "delete from spike", [])),
    ok = epgsql:close(Conn).

postgres_reconnect(_Config) ->
    {Proxy, Port} = tcp_proxy:start(?POSTGRES),
    {ok, Conn} = postgres(Port),
    Monitor = monitor(process, Conn),
    tcp_proxy:cut(Proxy),
    await_down(Monitor),
    ?assertEqual(failed, attempt(fun() -> postgres(Port) end)),
    tcp_proxy:restore(Proxy),
    {ok, Again} = postgres(Port),
    ?assertMatch({ok, _, [{1}]}, epgsql:equery(Again, "select 1", [])),
    ok = epgsql:close(Again),
    tcp_proxy:stop(Proxy).

amqp_publish_consume(_Config) ->
    {ok, Conn} = amqp(?AMQP),
    {ok, Channel} = amqp_connection:open_channel(Conn),
    #'confirm.select_ok'{} = amqp_channel:call(Channel, #'confirm.select'{}),
    #'queue.declare_ok'{queue = Queue} =
        amqp_channel:call(Channel, #'queue.declare'{exclusive = true}),
    ok = amqp_channel:cast(
        Channel, #'basic.publish'{routing_key = Queue}, #amqp_msg{payload = <<"event">>}
    ),
    true = amqp_channel:wait_for_confirms(Channel, 5),
    {#'basic.get_ok'{delivery_tag = Tag}, #amqp_msg{payload = Payload}} =
        amqp_channel:call(Channel, #'basic.get'{queue = Queue}),
    ?assertEqual(<<"event">>, Payload),
    ok = amqp_channel:cast(Channel, #'basic.ack'{delivery_tag = Tag}),
    ok = amqp_connection:close(Conn).

amqp_reconnect(_Config) ->
    {Proxy, Port} = tcp_proxy:start(?AMQP),
    {ok, Conn} = amqp(Port),
    Monitor = monitor(process, Conn),
    tcp_proxy:cut(Proxy),
    await_down(Monitor),
    ?assertMatch({error, _}, amqp(Port)),
    tcp_proxy:restore(Proxy),
    {ok, Again} = amqp(Port),
    {ok, _} = amqp_connection:open_channel(Again),
    ok = amqp_connection:close(Again),
    tcp_proxy:stop(Proxy).

mongo(Port) ->
    {ok, Conn} = mc_worker_api:connect([{database, ?DB}, {host, "127.0.0.1"}, {port, Port}]),
    Conn.

fresh_collection(Coll) ->
    Conn = mongo(?MONGO),
    mc_worker_api:delete(Conn, Coll, #{}),
    {true, _} = mc_worker_api:command(Conn, {<<"createIndexes">>, Coll, <<"indexes">>,
        [{<<"key">>, {<<"_id">>, 1}, <<"name">>, <<"_id_">>}]}),
    Conn.

insert(Coll, Id) ->
    {<<"insert">>, Coll, <<"documents">>, [{<<"_id">>, Id}]}.

count(Conn, Coll) ->
    mc_worker_api:count(Conn, Coll, #{<<"_id">> => #{<<"$gte">> => 0}}).

postgres(Port) ->
    epgsql:connect(#{
        host => "127.0.0.1",
        port => Port,
        username => "postgres",
        password => "",
        database => "mfw_financial",
        timeout => 2000
    }).

amqp(Port) ->
    amqp_connection:start(#amqp_params_network{
        host = "127.0.0.1", port = Port, connection_timeout = 2000
    }).

attempt(Connect) ->
    try Connect() of
        {error, _} -> failed;
        {ok, _} -> connected
    catch
        exit:_ -> failed
    end.

await_down(Monitor) ->
    receive
        {'DOWN', Monitor, process, _, _} -> ok
    after 5000 -> ct:fail(connection_not_closed)
    end.

eventually(Check) ->
    eventually(Check, 100).

eventually(_Check, 0) ->
    timeout;
eventually(Check, Attempts) ->
    case Check() of
        true ->
            ok;
        false ->
            timer:sleep(50),
            eventually(Check, Attempts - 1)
    end.
