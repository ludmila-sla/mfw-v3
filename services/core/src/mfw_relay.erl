-module(mfw_relay).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([start_link/1]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

-define(BATCH, 100).
-define(CONFIRM_SECONDS, 5).

-type state() :: #{interval := pos_integer(), names := map()}.

-spec start_link(mfw_config:config()) -> gen_server:start_ret().
start_link(Config) ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, Config, []).

-spec init(mfw_config:config()) -> {ok, state()}.
init(#{outbox_interval := Interval, mongo_database := Database}) ->
    schedule(Interval),
    {ok, #{interval => Interval, names => mfw_broker:names(Database)}}.

-spec handle_call(term(), gen_server:from(), state()) -> {reply, ignored, state()}.
handle_call(_, _, State) ->
    {reply, ignored, State}.

-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_, State) ->
    {noreply, State}.

-spec handle_info(term(), state()) -> {noreply, state()}.
handle_info(relay, #{interval := Interval, names := Names} = State) ->
    try
        relay(Names)
    catch
        throw:unavailable -> ok;
        Class:Reason -> ?LOG_WARNING(#{event => relay_failed, class => Class, reason => Reason})
    end,
    schedule(Interval),
    {noreply, State};
handle_info(_, State) ->
    {noreply, State}.

relay(Names) ->
    Connection = mfw_dependency:connection(mfw_broker),
    case mfw_outbox:pending(?BATCH) of
        [] ->
            ok;
        Events ->
            {ok, Channel} = amqp_connection:open_channel(Connection),
            try
                #'confirm.select_ok'{} = amqp_channel:call(Channel, #'confirm.select'{}),
                ok = mfw_broker:declare(Channel, Names),
                lists:foreach(fun(Event) -> publish(Channel, Names, Event) end, Events)
            after
                close(Channel)
            end
    end.

close(Channel) ->
    try
        ok = amqp_channel:close(Channel)
    catch
        _:_ -> ok
    end.

publish(Channel, #{exchange := Exchange}, #{<<"_id">> := Id, <<"type">> := Type} = Event) ->
    Envelope = #{
        id => Id,
        type => Type,
        version => maps:get(<<"version">>, Event),
        occurredAt => list_to_binary(calendar:system_time_to_rfc3339(
            maps:get(<<"occurredAt">>, Event), [{unit, millisecond}, {offset, "Z"}])),
        source => <<"core">>,
        correlationId => maps:get(<<"correlationId">>, Event),
        data => maps:get(<<"data">>, Event)
    },
    Message = #amqp_msg{
        props = #'P_basic'{delivery_mode = 2, content_type = <<"application/json">>,
            message_id = Id},
        payload = iolist_to_binary(json:encode(Envelope))
    },
    ok = amqp_channel:call(Channel,
        #'basic.publish'{exchange = Exchange, routing_key = Type}, Message),
    true = amqp_channel:wait_for_confirms(Channel, ?CONFIRM_SECONDS),
    ok = mfw_outbox:sent(Id),
    ok = mfw_metrics:count(<<"mfw_events_published_total">>),
    ?LOG_INFO(#{event => event_published, type => Type, event_id => Id,
        request_id => maps:get(<<"correlationId">>, Event)}).

schedule(Interval) ->
    _ = erlang:send_after(Interval, self(), relay),
    ok.
