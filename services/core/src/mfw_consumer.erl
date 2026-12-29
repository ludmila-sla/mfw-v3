-module(mfw_consumer).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([start_link/1]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

-define(COLLECTION, <<"consumed">>).
-define(RETRY_MS, 500).
-define(ATTEMPTS, 3).

-type state() :: #{names := map(), channel := pid() | undefined}.

-spec start_link(mfw_config:config()) -> gen_server:start_ret().
start_link(Config) ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, Config, []).

-spec init(mfw_config:config()) -> {ok, state()}.
init(#{mongo_database := Database}) ->
    self() ! subscribe,
    {ok, #{names => mfw_broker:names(Database), channel => undefined}}.

-spec handle_call(term(), gen_server:from(), state()) -> {reply, ignored, state()}.
handle_call(_, _, State) ->
    {reply, ignored, State}.

-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_, State) ->
    {noreply, State}.

-spec handle_info(term(), state()) -> {noreply, state()}.
handle_info(subscribe, #{channel := undefined, names := Names} = State) ->
    try
        {noreply, State#{channel := subscribe(Names)}}
    catch
        Class:Reason ->
            Class =:= throw orelse
                ?LOG_WARNING(#{event => subscribe_failed, class => Class, reason => Reason}),
            retry(),
            {noreply, State}
    end;
handle_info({#'basic.deliver'{delivery_tag = Tag}, #amqp_msg{payload = Payload}},
        #{channel := Channel} = State) when is_pid(Channel) ->
    ok = settle(Channel, Tag, consume(Payload, ?ATTEMPTS)),
    {noreply, State};
handle_info({'DOWN', _, process, Channel, _}, #{channel := Channel} = State) ->
    retry(),
    {noreply, State#{channel := undefined}};
handle_info(_, State) ->
    {noreply, State}.

subscribe(#{queue := Queue} = Names) ->
    {ok, Channel} = amqp_connection:open_channel(mfw_dependency:connection(mfw_broker)),
    _ = erlang:monitor(process, Channel),
    ok = mfw_broker:declare(Channel, Names),
    #'basic.qos_ok'{} = amqp_channel:call(Channel, #'basic.qos'{prefetch_count = 10}),
    #'basic.consume_ok'{} =
        amqp_channel:subscribe(Channel, #'basic.consume'{queue = Queue}, self()),
    Channel.

consume(Payload, Attempts) ->
    ok = logger:set_process_metadata(#{}),
    try
        #{<<"id">> := Id, <<"type">> := _, <<"data">> := _} = Event = json:decode(Payload),
        ok = logger:set_process_metadata(
            #{request_id => maps:get(<<"correlationId">>, Event, Id)}),
        Settled = handle(Id, Event),
        ok = mfw_metrics:count(<<"mfw_events_consumed_total">>),
        ?LOG_INFO(#{event => event_consumed, event_id => Id}),
        Settled
    catch
        throw:unavailable ->
            requeue;
        Class:Reason when Attempts > 1 ->
            ?LOG_WARNING(#{event => event_retry, class => Class, reason => Reason}),
            timer:sleep(100),
            consume(Payload, Attempts - 1);
        Class:Reason ->
            ok = mfw_metrics:count(<<"mfw_events_dead_lettered_total">>),
            ?LOG_ERROR(#{event => event_dead_lettered, class => Class, reason => Reason}),
            reject
    end.

handle(Id, Event) ->
    case mfw_db:count(?COLLECTION, #{<<"_id">> => Id}) of
        0 ->
            Handler = application:get_env(mfw_core, event_handler, fun mfw_events:handle/1),
            ok = Handler(Event),
            _ = mfw_db:insert(?COLLECTION, #{<<"_id">> => Id, <<"at">> => mfw_clock:now_ms()}),
            ack;
        _ ->
            ack
    end.

settle(Channel, Tag, ack) ->
    amqp_channel:cast(Channel, #'basic.ack'{delivery_tag = Tag});
settle(Channel, Tag, reject) ->
    amqp_channel:cast(Channel, #'basic.reject'{delivery_tag = Tag, requeue = false});
settle(Channel, Tag, requeue) ->
    timer:sleep(?RETRY_MS),
    amqp_channel:cast(Channel, #'basic.reject'{delivery_tag = Tag, requeue = true}).

retry() ->
    _ = erlang:send_after(?RETRY_MS, self(), subscribe),
    ok.
