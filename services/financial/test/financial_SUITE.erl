-module(financial_SUITE).

-include_lib("common_test/include/ct.hrl").
-include_lib("stdlib/include/assert.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([migrations/1, idempotent/1, dead_letter/1, outage/1, isolation/1, health/1]).
-export([tracing/1, metrics/1, log/2, production_config/1]).

-define(PREFIX, <<"mfw_test_financial">>).
-define(DATABASE, "mfw_financial_test").

all() ->
    [migrations, idempotent, dead_letter, outage, isolation, health, tracing, metrics, production_config].

init_per_suite(Config) ->
    ok = fin_test:start(?DATABASE, ?PREFIX),
    Config.

end_per_suite(_Config) ->
    ok = fin_test:stop(?DATABASE, ?PREFIX).

migrations(_Config) ->
    ?assertEqual([], fin_migrations:run()),
    ?assertEqual([{<<"001_events.sql">>}, {<<"002_ledger.sql">>}, {<<"003_subscriptions.sql">>}, {<<"004_payouts.sql">>},
            {<<"005_export.sql">>}],
        fin_test:sql("SELECT version FROM schema_migrations ORDER BY version")).

idempotent(_Config) ->
    Event = reading(<<"once">>, 30000),
    ok = publish(Event),
    ok = publish(Event),
    ok = publish(reading(<<"marker">>, 1)),
    ok = fin_test:wait_until(fun() -> count("event_id = 'marker'") =:= 1 end),
    ?assertEqual(1, count("event_id = 'once'")),
    ?assertEqual(duplicate, fin_events:handle(Event)).

dead_letter(_Config) ->
    ok = publish(reading(<<"invalid">>, 0)),
    #{dead_queue := Dead} = fin_broker:names(?PREFIX),
    {ok, Channel} = channel(),
    ok = fin_test:wait_until(fun() ->
        case amqp_channel:call(Channel, #'basic.get'{queue = Dead, no_ack = true}) of
            {#'basic.get_ok'{}, _} -> true;
            #'basic.get_empty'{} -> false
        end
    end),
    ?assertEqual([], fin_test:sql("SELECT event_id FROM processed_events WHERE event_id = 'invalid'")).

outage(_Config) ->
    Saved = persistent_term:get(fin_config),
    ok = persistent_term:put(fin_config, Saved#{pg_port := 1}),
    ok = publish(reading(<<"later">>, 1000)),
    timer:sleep(1500),
    ok = persistent_term:put(fin_config, Saved),
    ok = fin_test:wait_until(fun() -> count("event_id = 'later'") =:= 1 end).

isolation(_Config) ->
    {ok, Applications} = application:get_key(mfw_financial, applications),
    ?assertNot(lists:member(mongodb, Applications)),
    ?assertEqual(non_existing, code:which(mc_worker_api)).

health(_Config) ->
    Port = ranch:get_port(fin_http),
    Url = "http://127.0.0.1:" ++ integer_to_list(Port),
    ?assertMatch({ok, {{_, 200, _}, _, _}}, httpc:request(Url ++ "/health")),
    ?assertMatch({ok, {{_, 200, _}, _, _}}, httpc:request(Url ++ "/ready")).

log(#{msg := {report, #{event := event_consumed}}, meta := #{request_id := Id}}, #{config := Test}) ->
    Test ! {consumed, Id},
    ok;
log(_, _) ->
    ok.

tracing(_Config) ->
    ok = logger:add_handler(?MODULE, ?MODULE, #{config => self()}),
    Id = <<"rastreio-0000000001">>,
    ok = publish((reading(<<"traced">>, 1000))#{<<"correlationId">> => Id}),
    receive
        {consumed, Id} -> ok
    after 5000 -> ct:fail(not_traced)
    end,
    ok = logger:remove_handler(?MODULE),
    Url = "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(fin_http)) ++ "/v1/earnings",
    Headers = [{"x-request-id", binary_to_list(Id)}],
    {ok, {{_, 401, _}, Response, Body}} =
        httpc:request(get, {Url, Headers}, [], [{body_format, binary}]),
    ?assertEqual(binary_to_list(Id), proplists:get_value("x-request-id", Response)),
    ?assertMatch(#{<<"requestId">> := Id}, json:decode(Body)).

metrics(_Config) ->
    Url = "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(fin_http)) ++ "/metrics",
    true = os:putenv("MFW_METRICS_TOKEN", "segredo"),
    ?assertMatch({ok, {{_, 404, _}, _, _}}, httpc:request(Url)),
    {ok, {{_, 200, _}, _, Body}} =
        httpc:request(get, {Url, [{"authorization", "Bearer segredo"}]}, [], []),
    true = os:unsetenv("MFW_METRICS_TOKEN"),
    lists:foreach(fun(Series) -> ?assertNotEqual(nomatch, string:find(Body, Series)) end, [
        "mfw_financial_dependency_up{name=\"postgres\"} 1",
        "mfw_financial_events_consumed_total",
        "mfw_financial_outbox_pending ",
        ".financial.dlq\"}"
    ]).

production_config(_Config) ->
    true = os:putenv("MFW_ENV", "production"),
    ?assertError({invalid_config, _}, fin_config:load()),
    true = os:unsetenv("MFW_ENV").

reading(Id, Milliseconds) ->
    #{<<"id">> => Id, <<"type">> => <<"reading.credited">>, <<"version">> => 1,
        <<"occurredAt">> => <<"2026-12-28T12:00:00.000Z">>,
        <<"data">> => #{<<"userId">> => <<"u">>, <<"bookId">> => <<"b">>,
            <<"chapterId">> => <<"c">>, <<"authorId">> => <<"a">>,
            <<"milliseconds">> => Milliseconds}}.

channel() ->
    amqp_connection:open_channel(fin_dependency:connection(fin_broker)).

publish(Event) ->
    {ok, Channel} = channel(),
    #{exchange := Exchange} = fin_broker:names(?PREFIX),
    ok = amqp_channel:call(Channel,
        #'basic.publish'{exchange = Exchange, routing_key = <<"reading.credited">>},
        #amqp_msg{payload = iolist_to_binary(json:encode(Event))}),
    amqp_channel:close(Channel).

count(Where) ->
    [{Count}] = fin_test:sql("SELECT count(*) FROM reading_credits WHERE " ++ Where),
    Count.
