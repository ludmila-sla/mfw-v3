-module(fin_metrics).

-include_lib("amqp_client/include/amqp_client.hrl").

-export([table/0, count/1, count/2, init/2]).

-define(TABLE, fin_metrics).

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
        {<<"mfw_financial_dependency_up{name=\"postgres\"}">>, up(fin_db:status())},
        {<<"mfw_financial_dependency_up{name=\"rabbitmq\"}">>,
            up(fin_dependency:status(fin_broker))},
        {<<"mfw_financial_dependency_up{name=\"consumer\"}">>, up(fin_consumer:status())}
    ],
    Dependencies ++ gauge(fun outbox/0) ++ gauge(fun queues/0).

up(up) -> 1;
up(down) -> 0.

gauge(Fun) ->
    try
        Fun()
    catch
        _:_ -> []
    end.

outbox() ->
    {_, [{Pending}]} = fin_db:transaction(fun(Connection) ->
        fin_db:query(Connection, "SELECT count(*) FROM outbox WHERE sent_at IS NULL", [])
    end),
    [{<<"mfw_financial_outbox_pending">>, Pending}].

queues() ->
    #{events_prefix := Prefix} = persistent_term:get(fin_config),
    #{queue := Queue, dead_queue := Dead} = fin_broker:names(Prefix),
    [depth(Name) || Name <- [Queue, Dead]].

depth(Queue) ->
    {ok, Channel} = amqp_connection:open_channel(fin_dependency:connection(fin_broker)),
    #'queue.declare_ok'{message_count = Messages} =
        amqp_channel:call(Channel, #'queue.declare'{queue = Queue, passive = true}),
    ok = amqp_channel:close(Channel),
    {<<"mfw_financial_queue_messages{queue=\"", Queue/binary, "\"}">>, Messages}.
