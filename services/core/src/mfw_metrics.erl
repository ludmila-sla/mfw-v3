-module(mfw_metrics).

-include_lib("amqp_client/include/amqp_client.hrl").

-export([table/0, count/1, count/2, init/2]).

-define(TABLE, mfw_metrics).

-spec table() -> ok.
table() ->
    ?TABLE = ets:new(?TABLE, [named_table, public, set, {write_concurrency, true}]),
    ok.

-spec count(binary()) -> ok.
count(Series) ->
    count(Series, 1).

-spec count(binary(), non_neg_integer()) -> ok.
count(Series, Amount) ->
    _ = ets:update_counter(?TABLE, Series, Amount, {Series, 0}),
    ok.

-spec init(cowboy_req:req(), metrics) -> {ok, cowboy_req:req(), metrics}.
init(Request, metrics) ->
    Reply =
        case allowed(cowboy_req:header(<<"authorization">>, Request, <<>>)) of
            true ->
                cowboy_req:reply(200, #{<<"content-type">> => <<"text/plain; version=0.0.4">>},
                    render(), Request);
            false ->
                cowboy_req:reply(404, Request)
        end,
    {ok, Reply, metrics}.

allowed(<<"Bearer ", Given/binary>>) ->
    case os:getenv("MFW_METRICS_TOKEN", "") of
        "" ->
            false;
        Token ->
            crypto:hash_equals(crypto:hash(sha256, Token), crypto:hash(sha256, Given))
    end;
allowed(_) ->
    false.

render() ->
    Counters = lists:sort(ets:tab2list(?TABLE)),
    [[Series, $\s, integer_to_binary(Value), $\n] || {Series, Value} <- Counters ++ gauges()].

gauges() ->
    Dependencies = [
        {<<"mfw_dependency_up{name=\"", (atom_to_binary(Name))/binary, "\"}">>,
            up(mfw_dependency:status(Name))}
     || Name <- [mfw_mongo, mfw_redis, mfw_broker]
    ],
    Dependencies ++
        gauge(fun() ->
            [{<<"mfw_outbox_pending">>, mfw_db:count(<<"outbox">>, #{<<"sent">> => false})}]
        end) ++
        gauge(fun queues/0).

up(up) -> 1;
up(down) -> 0.

gauge(Fun) ->
    try
        Fun()
    catch
        _:_ -> []
    end.

queues() ->
    #{mongo_database := Database} = persistent_term:get(mfw_config),
    #{queue := Queue, dead_queue := Dead, financial_dead_queue := FinancialDead} =
        mfw_broker:names(Database),
    [depth(Name) || Name <- [Queue, Dead, FinancialDead]].

depth(Queue) ->
    {ok, Channel} = amqp_connection:open_channel(mfw_dependency:connection(mfw_broker)),
    #'queue.declare_ok'{message_count = Messages} =
        amqp_channel:call(Channel, #'queue.declare'{queue = Queue, passive = true}),
    ok = amqp_channel:close(Channel),
    {<<"mfw_queue_messages{queue=\"", Queue/binary, "\"}">>, Messages}.
