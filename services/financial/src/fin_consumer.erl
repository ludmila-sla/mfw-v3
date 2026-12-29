-module(fin_consumer).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([start_link/1, status/0]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

-define(RETRY_MS, 500).
-define(ATTEMPTS, 3).
-define(CALL_MS, 500).

-type state() :: #{names := fin_broker:names(), channel := pid() | undefined}.

-spec start_link(fin_config:config()) -> gen_server:start_ret().
start_link(Config) ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, Config, []).

-spec status() -> up | down.
status() ->
    try
        gen_server:call(?MODULE, status, ?CALL_MS)
    catch
        exit:_ -> down
    end.

-spec init(fin_config:config()) -> {ok, state()}.
init(#{events_prefix := Prefix}) ->
    self() ! subscribe,
    {ok, #{names => fin_broker:names(Prefix), channel => undefined}}.

-spec handle_call(status, gen_server:from(), state()) -> {reply, up | down, state()}.
handle_call(status, _, #{channel := undefined} = State) ->
    {reply, down, State};
handle_call(status, _, State) ->
    {reply, up, State}.

-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_, State) ->
    {noreply, State}.

-spec handle_info(term(), state()) -> {noreply, state()}.
handle_info(subscribe, #{channel := undefined, names := Names} = State) ->
    try
        _ = fin_migrations:run(),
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
    {ok, Channel} = amqp_connection:open_channel(fin_dependency:connection(fin_broker)),
    _ = erlang:monitor(process, Channel),
    ok = fin_broker:declare(Channel, Names),
    #'basic.qos_ok'{} = amqp_channel:call(Channel, #'basic.qos'{prefetch_count = 10}),
    #'basic.consume_ok'{} =
        amqp_channel:subscribe(Channel, #'basic.consume'{queue = Queue}, self()),
    Channel.

consume(Payload, Attempts) ->
    ok = logger:set_process_metadata(#{}),
    try
        #{<<"id">> := Id} = Event = json:decode(Payload),
        ok = logger:set_process_metadata(
            #{request_id => maps:get(<<"correlationId">>, Event, Id)}),
        Outcome = fin_events:handle(Event),
        ok = fin_metrics:count(<<"mfw_financial_events_consumed_total">>),
        ?LOG_INFO(#{event => event_consumed, event_id => Id, outcome => Outcome}),
        ack
    catch
        throw:unavailable ->
            requeue;
        Class:Reason when Attempts > 1 ->
            ?LOG_WARNING(#{event => event_retry, class => Class, reason => Reason}),
            timer:sleep(100),
            consume(Payload, Attempts - 1);
        Class:Reason ->
            ok = fin_metrics:count(<<"mfw_financial_events_dead_lettered_total">>),
            ?LOG_ERROR(#{event => event_dead_lettered, class => Class, reason => Reason}),
            reject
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
