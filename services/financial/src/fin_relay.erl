-module(fin_relay).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([start_link/1]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

-define(BATCH, 50).
-define(CONFIRM_SECONDS, 5).

-type state() :: #{interval := pos_integer(), names := fin_broker:names()}.

-spec start_link(fin_config:config()) -> gen_server:start_ret().
start_link(Config) ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, Config, []).

-spec init(fin_config:config()) -> {ok, state()}.
init(#{outbox_interval := Interval, events_prefix := Prefix}) ->
    schedule(Interval),
    {ok, #{interval => Interval, names => fin_broker:names(Prefix)}}.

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
    Broker = fin_dependency:connection(fin_broker),
    fin_db:transaction(fun(Connection) ->
        case fin_outbox:pending(Connection, ?BATCH) of
            [] ->
                ok;
            Events ->
                {ok, Channel} = amqp_connection:open_channel(Broker),
                try
                    #'confirm.select_ok'{} =
                        amqp_channel:call(Channel, #'confirm.select'{}),
                    ok = fin_broker:declare(Channel, Names),
                    lists:foreach(fun(Event) ->
                        ok = publish(Channel, Names, Event),
                        ok = fin_outbox:sent(Connection, element(1, Event))
                    end, Events)
                after
                    close(Channel)
                end
        end
    end).

publish(Channel, #{exchange := Exchange}, {Id, Type, Data, At}) ->
    Envelope = #{id => Id, type => Type, version => 1, occurredAt => At,
        source => <<"financial">>, correlationId => Id, data => json:decode(Data)},
    Message = #amqp_msg{
        props = #'P_basic'{delivery_mode = 2, content_type = <<"application/json">>,
            message_id = Id},
        payload = iolist_to_binary(json:encode(Envelope))},
    ok = amqp_channel:call(Channel,
        #'basic.publish'{exchange = Exchange, routing_key = Type}, Message),
    true = amqp_channel:wait_for_confirms(Channel, ?CONFIRM_SECONDS),
    ok.

close(Channel) ->
    try
        ok = amqp_channel:close(Channel)
    catch
        _:_ -> ok
    end.

schedule(Interval) ->
    _ = erlang:send_after(Interval, self(), relay),
    ok.
