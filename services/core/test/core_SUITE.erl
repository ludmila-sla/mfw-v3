-module(core_SUITE).

-behaviour(mfw_handler).

-include_lib("common_test/include/ct.hrl").
-include_lib("stdlib/include/assert.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([financial_queue_declared_with_core/1]).
-export([all/0, init_per_suite/1, end_per_suite/1, init_per_testcase/2, end_per_testcase/2]).
-export([handle/3, log/2]).
-export([
    health_ok/1, production_rejects_local_defaults/1, presign_accepts_endpoint_without_port/1,
    health_mongo_down/1,
    health_redis_down/1,
    health_mongo_stalled/1,
    boot_with_dependencies_down/1,
    request_id/1,
    unknown_route/1,
    method_not_allowed/1,
    crash_hides_details/1,
    log_lines_are_json/1,
    invalid_config/1,
    request_is_logged/1,
    health_redis_stalled/1,
    health_mongo_half_open/1,
    health_redis_half_open/1,
    mongo_stalled_at_boot/1,
    mongo_requires_primary/1,
    redis_down_is_not_reported_connected/1,
    crash_log_has_no_request_data/1,
    unencodable_result_is_internal_error/1
]).

all() ->
    [
        health_ok,
        production_rejects_local_defaults,
        presign_accepts_endpoint_without_port,
        financial_queue_declared_with_core,
        health_mongo_down,
        health_redis_down,
        health_mongo_stalled,
        boot_with_dependencies_down,
        request_id,
        unknown_route,
        method_not_allowed,
        crash_hides_details,
        log_lines_are_json,
        request_is_logged,
        invalid_config,
        health_redis_stalled,
        health_mongo_half_open,
        health_redis_half_open,
        mongo_stalled_at_boot,
        mongo_requires_primary,
        redis_down_is_not_reported_connected,
        crash_log_has_no_request_data,
        unencodable_result_is_internal_error
    ].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(inets),
    true = os:putenv("MFW_MONGO_DATABASE", "mfw_test_core"),
    Config.

end_per_suite(_Config) ->
    ok = mfw_test:drop_queues(<<"mfw_test_core">>),
    true = os:unsetenv("MFW_MONGO_DATABASE"),
    ok.

init_per_testcase(_Case, Config) ->
    {MongoProxy, MongoPort} = tcp_proxy:start(27018),
    {RedisProxy, RedisPort} = tcp_proxy:start(6380),
    true = os:putenv("MFW_MONGO_PORT", integer_to_list(MongoPort)),
    true = os:putenv("MFW_REDIS_PORT", integer_to_list(RedisPort)),
    true = os:putenv("MFW_HTTP_PORT", "0"),
    {ok, _} = application:ensure_all_started(mfw_core),
    wait_for(200),
    [{mongo, MongoProxy}, {redis, RedisProxy} | Config].

end_per_testcase(_Case, Config) ->
    ok = application:stop(mfw_core),
    ok = tcp_proxy:stop(?config(mongo, Config)),
    ok = tcp_proxy:stop(?config(redis, Config)).

presign_accepts_endpoint_without_port(_Config) ->
    Previous = persistent_term:get(mfw_config, undefined),
    Base = mfw_config:load(),
    ok = persistent_term:put(mfw_config, Base#{s3_public_endpoint := <<"https://media.example.test">>}),
    try
        <<"https://media.example.test/mfw/a.png?", Query/binary>> = mfw_s3:view_url(<<"a.png">>),
        {_, _} = binary:match(Query, <<"X-Amz-Signature=">>)
    after
        case Previous of
            undefined -> persistent_term:erase(mfw_config);
            _ -> persistent_term:put(mfw_config, Previous)
        end
    end.

financial_queue_declared_with_core(_Config) ->
    #{exchange := _, financial := Queue} = mfw_broker:names(<<"mfw_test_core">>),
    {ok, Connection} = amqp_connection:start(#amqp_params_network{port = 5673}),
    ok = mfw_test:wait_until(fun() ->
        {ok, Channel} = amqp_connection:open_channel(Connection),
        try amqp_channel:call(Channel, #'queue.declare'{queue = Queue, passive = true}) of
            #'queue.declare_ok'{} -> true
        catch
            exit:_ -> false
        end
    end),
    ok = amqp_connection:close(Connection).

production_rejects_local_defaults(_Config) ->
    true = os:putenv("MFW_ENV", "production"),
    ?assertError({invalid_config, _}, mfw_config:load()),
    true = os:unsetenv("MFW_ENV"),
    Saved = persistent_term:get(mfw_config),
    ok = persistent_term:put(mfw_config, Saved#{fake_sms := false}),
    ?assertEqual(unavailable, mfw_sms:send(<<"+5511999999999">>, <<"000000">>)),
    ok = persistent_term:put(mfw_config, Saved).

health_ok(_Config) ->
    {200, Headers, Body} = request(get, "/v1/health", []),
    ?assertEqual(#{<<"status">> => <<"ok">>}, json:decode(Body)),
    ?assertMatch("application/json", header("content-type", Headers)),
    ?assertEqual(32, length(header("x-request-id", Headers))),
    ?assertMatch({200, _, <<>>}, request(head, "/v1/health", [])).

health_mongo_down(Config) ->
    down_and_back(?config(mongo, Config)).

health_redis_down(Config) ->
    down_and_back(?config(redis, Config)).

health_mongo_stalled(Config) ->
    stalled_and_back(?config(mongo, Config)).

health_redis_stalled(Config) ->
    stalled_and_back(?config(redis, Config)).

health_mongo_half_open(Config) ->
    half_open(?config(mongo, Config)).

health_redis_half_open(Config) ->
    half_open(?config(redis, Config)).

mongo_stalled_at_boot(Config) ->
    Proxy = ?config(mongo, Config),
    ok = application:stop(mfw_core),
    ok = tcp_proxy:stall(Proxy),
    {ok, _} = application:ensure_all_started(mfw_core),
    timer:sleep(6000),
    ?assertMatch({503, _, _}, request(get, "/v1/health", [])),
    ok = tcp_proxy:restore(Proxy),
    wait_for(200).

mongo_requires_primary(_Config) ->
    ?assertEqual(ok, mfw_mongo:writable({true, #{<<"isWritablePrimary">> => true}})),
    ?assertMatch({error, _}, mfw_mongo:writable({true, #{<<"isWritablePrimary">> => false}})),
    ?assertMatch({error, _}, mfw_mongo:writable({false, #{}})).

redis_down_is_not_reported_connected(Config) ->
    ok = application:stop(mfw_core),
    ok = tcp_proxy:cut(?config(redis, Config)),
    ok = logger:add_handler(capture, ?MODULE, #{config => self()}),
    {ok, _} = application:ensure_all_started(mfw_core),
    timer:sleep(1500),
    ok = logger:remove_handler(capture),
    Connected = [
        Name
     || {logged, #{event := dependency_connected, dependency := Name}, _} <- mailbox()
    ],
    ?assertEqual([mfw_broker, mfw_mongo], lists:sort(Connected)).

crash_log_has_no_request_data(_Config) ->
    ok = use_test_handler(),
    ok = logger:add_handler(capture, ?MODULE, #{config => self()}),
    Secrets = [{"authorization", "Bearer secret-token"}, {"cookie", "sid=secret-cookie"}],
    ?assertMatch({500, _, _}, request(get, "/boom", Secrets)),
    ?assertMatch({500, _, _}, request(get, "/clause", Secrets)),
    timer:sleep(100),
    ok = logger:remove_handler(capture),
    Crashes = [
        mfw_log_formatter:format(#{level => error, msg => {report, Report}, meta => Meta#{time => 0}}, #{})
     || {logged, #{event := request_crashed} = Report, Meta} <- mailbox()
    ],
    ?assertEqual(2, length(Crashes)),
    Output = unicode:characters_to_binary(Crashes),
    ?assertEqual(nomatch, binary:match(Output, [<<"secret">>, <<"127,0,0,1">>])),
    ?assertNotEqual(nomatch, binary:match(Output, <<"function_clause">>)),
    ?assertNotEqual(nomatch, binary:match(Output, <<"core_SUITE">>)).

unencodable_result_is_internal_error(_Config) ->
    ok = use_test_handler(),
    {500, Headers, Body} = request(get, "/unencodable", []),
    assert_error(<<"internal">>, Headers, Body).

boot_with_dependencies_down(Config) ->
    ok = application:stop(mfw_core),
    ok = tcp_proxy:cut(?config(mongo, Config)),
    ok = tcp_proxy:cut(?config(redis, Config)),
    {ok, _} = application:ensure_all_started(mfw_core),
    ?assertMatch({503, _, _}, request(get, "/v1/health", [])),
    ok = tcp_proxy:restore(?config(mongo, Config)),
    ok = tcp_proxy:restore(?config(redis, Config)),
    wait_for(200).

request_id(_Config) ->
    Valid = "abc-123_XYZ",
    {200, Echoed, _} = request(get, "/v1/health", [{"x-request-id", Valid}]),
    ?assertEqual(Valid, header("x-request-id", Echoed)),
    lists:foreach(
        fun(Invalid) ->
            {200, Headers, _} = request(get, "/v1/health", [{"x-request-id", Invalid}]),
            ?assertNotEqual(Invalid, header("x-request-id", Headers))
        end,
        ["short", "has spaces inside", lists:duplicate(65, $a), "quote\"in-the-id"]
    ).

unknown_route(_Config) ->
    {404, Headers, Body} = request(get, "/v1/nope", []),
    assert_error(<<"not_found">>, Headers, Body).

method_not_allowed(_Config) ->
    {405, Headers, Body} = request(post, "/v1/health", []),
    ?assertEqual("GET, HEAD", header("allow", Headers)),
    assert_error(<<"validation_failed">>, Headers, Body).

crash_hides_details(_Config) ->
    ok = use_test_handler(),
    {500, Headers, Body} = request(get, "/boom", []),
    assert_error(<<"internal">>, Headers, Body),
    ?assertEqual(nomatch, binary:match(Body, <<"private-detail">>)).

handle(probe, Request, anonymous) ->
    case cowboy_req:path(Request) of
        <<"/unencodable">> -> {ok, #{value => {not_json, value}}};
        <<"/boom">> -> error({'private-detail', cowboy_req:headers(Request)});
        <<"/clause">> -> only_atoms(cowboy_req:headers(Request))
    end.

only_atoms(Value) when is_atom(Value) ->
    Value.

use_test_handler() ->
    Route = {mfw_handler, {?MODULE, #{<<"GET">> => {probe, public}}}},
    Paths = [{Path, element(1, Route), element(2, Route)} || Path <- ["/boom", "/clause", "/unencodable"]],
    cowboy:set_env(mfw_http, dispatch, cowboy_router:compile([{'_', Paths}])).

stalled_and_back(Proxy) ->
    ok = tcp_proxy:stall(Proxy),
    wait_for(503),
    Started = erlang:monotonic_time(millisecond),
    ?assertMatch({503, _, _}, request(get, "/v1/health", [])),
    ?assert(erlang:monotonic_time(millisecond) - Started < 3000),
    ok = tcp_proxy:restore(Proxy),
    wait_for(200).

half_open(Proxy) ->
    ok = tcp_proxy:mute(Proxy),
    wait_for(503),
    wait_for(200).

mailbox() ->
    receive
        Message -> [Message | mailbox()]
    after 0 ->
        []
    end.

log_lines_are_json(_Config) ->
    Meta = #{time => 0, request_id => <<"abc-123_XYZ">>, pid => self()},
    Report = decode_log({report, #{event => request, status => 200, who => self()}}, Meta),
    ?assertMatch(
        #{
            <<"time">> := <<"1970-01-01T00:00:00.000000Z">>,
            <<"level">> := <<"info">>,
            <<"request_id">> := <<"abc-123_XYZ">>,
            <<"event">> := <<"request">>,
            <<"status">> := 200,
            <<"who">> := <<"<", _/binary>>
        },
        Report
    ),
    ?assertMatch(
        #{<<"message">> := <<"a\nb 1">>},
        decode_log({"a~nb ~p", [1]}, Meta)
    ),
    ?assertMatch(
        #{<<"message">> := <<"ação"/utf8>>},
        decode_log({string, <<"ação"/utf8>>}, Meta)
    ),
    ?assertMatch(#{<<"raw">> := _}, decode_log({report, [{raw, <<255, 0>>}]}, Meta)).

request_is_logged(_Config) ->
    ok = logger:add_handler(capture, ?MODULE, #{config => self()}),
    {200, Headers, _} = request(get, "/v1/health", [{"x-request-id", "logged-request-1"}]),
    ?assertEqual("logged-request-1", header("x-request-id", Headers)),
    receive
        {logged, #{event := request, status := 200, path := <<"/v1/health">>}, Meta} ->
            ?assertMatch(#{request_id := <<"logged-request-1">>}, Meta)
    after 1000 ->
        ct:fail(request_not_logged)
    end,
    ok = logger:remove_handler(capture).

log(#{msg := {report, Report}, meta := Meta}, #{config := Test}) ->
    Test ! {logged, Report, Meta};
log(_Event, _Config) ->
    ok.

invalid_config(_Config) ->
    true = os:putenv("MFW_HTTP_PORT", "80a"),
    ?assertError({invalid_config, "MFW_HTTP_PORT"}, mfw_config:load()),
    true = os:putenv("MFW_HTTP_PORT", "70000"),
    ?assertError({invalid_config, "MFW_HTTP_PORT"}, mfw_config:load()),
    true = os:putenv("MFW_HTTP_PORT", "0").

down_and_back(Proxy) ->
    Supervisor = whereis(mfw_core_sup),
    ok = tcp_proxy:cut(Proxy),
    {503, Headers, Body} = wait_for(503),
    assert_error(<<"internal">>, Headers, Body),
    ok = tcp_proxy:restore(Proxy),
    wait_for(200),
    ?assertEqual(Supervisor, whereis(mfw_core_sup)).

assert_error(Code, Headers, Body) ->
    Error = json:decode(Body),
    ?assertEqual([<<"code">>, <<"message">>, <<"requestId">>], lists:sort(maps:keys(Error))),
    #{<<"code">> := Code, <<"requestId">> := RequestId} = Error,
    ?assertEqual(header("x-request-id", Headers), binary_to_list(RequestId)).

decode_log(Message, Meta) ->
    Event = #{level => info, msg => Message, meta => Meta},
    json:decode(unicode:characters_to_binary(mfw_log_formatter:format(Event, #{}))).

request(Method, Path, Headers) ->
    Url = "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(mfw_http)) ++ Path,
    Sent = [{"connection", "close"} | Headers],
    Request =
        case Method of
            post -> {Url, Sent, "application/json", "{}"};
            _ -> {Url, Sent}
        end,
    {ok, {{_, Status, _}, ResponseHeaders, Body}} =
        httpc:request(Method, Request, [{timeout, 5000}], [{body_format, binary}]),
    {Status, ResponseHeaders, Body}.

header(Name, Headers) ->
    proplists:get_value(Name, Headers).

wait_for(Status) ->
    wait_for(Status, 150).

wait_for(Status, Attempts) ->
    case request(get, "/v1/health", []) of
        {Status, _, _} = Response ->
            Response;
        Other when Attempts =:= 0 ->
            ct:fail({unexpected, Other});
        _ ->
            timer:sleep(100),
            wait_for(Status, Attempts - 1)
    end.
