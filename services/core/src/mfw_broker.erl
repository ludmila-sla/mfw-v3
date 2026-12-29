-module(mfw_broker).

-include_lib("amqp_client/include/amqp_client.hrl").

-export([spec/1, names/1, declare/2, remove/2]).

-define(CONNECT_MS, 1000).

-type names() :: #{exchange := binary(), queue := binary(), dead := binary(),
    dead_queue := binary(), financial := binary(), financial_dead := binary(),
    financial_dead_queue := binary()}.

-spec spec(mfw_config:config()) -> mfw_dependency:spec().
spec(#{rabbit_host := Host, rabbit_port := Port, rabbit_user := User,
        rabbit_password := Password}) ->
    Params = #amqp_params_network{host = Host, port = Port, username = User,
        password = Password, connection_timeout = ?CONNECT_MS, heartbeat = 10},
    #{
        connect => fun() -> connect(Params) end,
        ping => fun ping/1
    }.

connect(Params) ->
    case amqp_connection:start(Params) of
        {ok, Connection} ->
            true = link(Connection),
            {ok, Connection};
        {error, Reason} ->
            {error, Reason}
    end.

ping(Connection) ->
    try amqp_connection:info(Connection, [is_closing]) of
        [{is_closing, false}] -> ok;
        Other -> {error, Other}
    catch
        Class:Reason -> {error, {Class, Reason}}
    end.

-spec names(binary()) -> names().
names(Prefix) ->
    #{
        exchange => <<Prefix/binary, ".events">>,
        queue => <<Prefix/binary, ".core">>,
        dead => <<Prefix/binary, ".dead">>,
        dead_queue => <<Prefix/binary, ".core.dlq">>,
        financial => <<Prefix/binary, ".financial">>,
        financial_dead => <<Prefix/binary, ".financial.dead">>,
        financial_dead_queue => <<Prefix/binary, ".financial.dlq">>
    }.

-spec declare(pid(), names()) -> ok.
declare(Channel, #{exchange := Exchange, queue := Queue, dead := Dead, dead_queue := DeadQueue} = Names) ->
    ok = declare_financial(Channel, Names),
    #'exchange.declare_ok'{} = amqp_channel:call(Channel,
        #'exchange.declare'{exchange = Exchange, type = <<"topic">>, durable = true}),
    #'exchange.declare_ok'{} = amqp_channel:call(Channel,
        #'exchange.declare'{exchange = Dead, type = <<"fanout">>, durable = true}),
    #'queue.declare_ok'{} = amqp_channel:call(Channel,
        #'queue.declare'{queue = DeadQueue, durable = true}),
    #'queue.bind_ok'{} = amqp_channel:call(Channel,
        #'queue.bind'{queue = DeadQueue, exchange = Dead}),
    #'queue.declare_ok'{} = amqp_channel:call(Channel,
        #'queue.declare'{queue = Queue, durable = true,
            arguments = [{<<"x-dead-letter-exchange">>, longstr, Dead}]}),
    #'queue.bind_ok'{} = amqp_channel:call(Channel,
        #'queue.bind'{queue = Queue, exchange = Exchange, routing_key = <<"#">>}),
    ok.

declare_financial(Channel, #{exchange := Exchange, financial := Queue, financial_dead := Dead,
        financial_dead_queue := DeadQueue}) ->
    #'exchange.declare_ok'{} = amqp_channel:call(Channel,
        #'exchange.declare'{exchange = Exchange, type = <<"topic">>, durable = true}),
    #'exchange.declare_ok'{} = amqp_channel:call(Channel,
        #'exchange.declare'{exchange = Dead, type = <<"fanout">>, durable = true}),
    #'queue.declare_ok'{} = amqp_channel:call(Channel,
        #'queue.declare'{queue = DeadQueue, durable = true}),
    #'queue.bind_ok'{} = amqp_channel:call(Channel,
        #'queue.bind'{queue = DeadQueue, exchange = Dead}),
    #'queue.declare_ok'{} = amqp_channel:call(Channel,
        #'queue.declare'{queue = Queue, durable = true,
            arguments = [{<<"x-dead-letter-exchange">>, longstr, Dead}]}),
    #'queue.bind_ok'{} = amqp_channel:call(Channel,
        #'queue.bind'{queue = Queue, exchange = Exchange, routing_key = <<"reading.*">>}),
    #'queue.bind_ok'{} = amqp_channel:call(Channel,
        #'queue.bind'{queue = Queue, exchange = Exchange, routing_key = <<"account.*">>}),
    ok.

-spec remove(pid(), names()) -> ok.
remove(Channel, #{exchange := Exchange, queue := Queue, dead := Dead, dead_queue := DeadQueue,
        financial := Financial, financial_dead := FinancialDead,
        financial_dead_queue := FinancialDeadQueue}) ->
    #'queue.delete_ok'{} = amqp_channel:call(Channel, #'queue.delete'{queue = Financial}),
    #'queue.delete_ok'{} = amqp_channel:call(Channel,
        #'queue.delete'{queue = FinancialDeadQueue}),
    #'exchange.delete_ok'{} = amqp_channel:call(Channel,
        #'exchange.delete'{exchange = FinancialDead}),
    #'queue.delete_ok'{} = amqp_channel:call(Channel, #'queue.delete'{queue = Queue}),
    #'queue.delete_ok'{} = amqp_channel:call(Channel, #'queue.delete'{queue = DeadQueue}),
    #'exchange.delete_ok'{} = amqp_channel:call(Channel, #'exchange.delete'{exchange = Exchange}),
    #'exchange.delete_ok'{} = amqp_channel:call(Channel, #'exchange.delete'{exchange = Dead}),
    ok.
