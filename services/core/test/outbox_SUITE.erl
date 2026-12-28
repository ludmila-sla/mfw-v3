-module(outbox_SUITE).

-include_lib("stdlib/include/assert.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([delivered/1, broker_down/1, duplicate/1, dead_letter/1]).

all() -> [delivered, broker_down, duplicate, dead_letter].

init_per_testcase(broker_down, Config) ->
    {Proxy, Port} = tcp_proxy:start(5673),
    ok = tcp_proxy:cut(Proxy),
    true = os:putenv("MFW_RABBIT_PORT", integer_to_list(Port)),
    ok = listen(),
    [{proxy, Proxy} | Config];
init_per_testcase(_Case, Config) ->
    ok = listen(),
    Config.

end_per_testcase(_Case, Config) ->
    ok = mfw_test:stop(),
    true = os:unsetenv("MFW_RABBIT_PORT"),
    ok = application:unset_env(mfw_core, event_handler),
    case proplists:get_value(proxy, Config) of
        undefined -> ok;
        Proxy -> tcp_proxy:stop(Proxy)
    end.

listen() ->
    _ = application:load(mfw_core),
    Test = self(),
    true = register(outbox_test, spawn(fun() -> forward(Test) end)),
    ok = application:set_env(mfw_core, event_handler, fun
        (#{<<"data">> := #{<<"fail">> := true}}) -> error(refused);
        (Event) -> outbox_test ! Event, ok
    end),
    mfw_test:start().

forward(Test) ->
    Monitor = monitor(process, Test),
    forward(Test, Monitor).

forward(Test, Monitor) ->
    receive
        {'DOWN', Monitor, _, _, _} -> ok;
        Message -> Test ! Message, forward(Test, Monitor)
    end.

delivered(_Config) ->
    publish_book(),
    #{<<"data">> := #{<<"bookId">> := _}, <<"source">> := <<"core">>} = next(<<"book.published">>),
    ?assertEqual(ok, mfw_test:wait_until(fun() -> mfw_outbox:pending(10) =:= [] end)).

broker_down(Config) ->
    publish_book(),
    timer:sleep(300),
    ?assertMatch([#{<<"type">> := <<"book.published">>}], mfw_outbox:pending(10)),
    ok = tcp_proxy:restore(proplists:get_value(proxy, Config)),
    #{} = next(<<"book.published">>),
    ?assertEqual(ok, mfw_test:wait_until(fun() -> mfw_outbox:pending(10) =:= [] end)).

duplicate(_Config) ->
    publish_book(),
    #{<<"id">> := Id} = Event = next(<<"book.published">>),
    ok = send(Event),
    ok = send(Event#{<<"id">> := <<"outro">>}),
    ?assertMatch(#{<<"id">> := <<"outro">>}, next(<<"book.published">>)),
    ?assertEqual(1, mfw_db:count(<<"consumed">>, #{<<"_id">> => Id})).

dead_letter(_Config) ->
    publish_book(),
    Event = next(<<"book.published">>),
    ok = send(Event#{<<"id">> := <<"ruim">>, <<"data">> := #{<<"fail">> => true}}),
    #{dead_queue := Queue} =
        mfw_broker:names(list_to_binary(os:getenv("MFW_MONGO_DATABASE"))),
    {ok, Channel} = amqp_connection:open_channel(mfw_dependency:connection(mfw_broker)),
    ?assertEqual(ok, mfw_test:wait_until(fun() ->
        case amqp_channel:call(Channel, #'basic.get'{queue = Queue, no_ack = true}) of
            {#'basic.get_ok'{}, #amqp_msg{}} -> true;
            #'basic.get_empty'{} -> false
        end
    end)).

send(Event) ->
    #{exchange := Exchange} =
        mfw_broker:names(list_to_binary(os:getenv("MFW_MONGO_DATABASE"))),
    {ok, Channel} = amqp_connection:open_channel(mfw_dependency:connection(mfw_broker)),
    ok = amqp_channel:call(Channel,
        #'basic.publish'{exchange = Exchange, routing_key = maps:get(<<"type">>, Event)},
        #amqp_msg{payload = iolist_to_binary(json:encode(Event))}),
    amqp_channel:close(Channel).

next(Type) ->
    receive
        #{<<"type">> := Type} = Event -> Event
    after 15000 ->
        error({not_received, Type})
    end.

publish_book() ->
    Ana = mfw_test:user(<<"ana">>),
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Ana, "/me/books", #{title => <<"Obra">>,
        synopsis => <<>>, category => <<"Contos">>, tags => [], age => <<"Livre">>, warnings => []}),
    Own = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Ana, <<Own/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Own/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Ana, Chapter,
        #{title => <<"Um">>, version => 0, blocks => [#{id => <<"a">>, text => <<"Oi">>}]}),
    {200, _} = mfw_test:put(Ana, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Ana, <<Own/binary, "/publish">>, #{}),
    ok.
