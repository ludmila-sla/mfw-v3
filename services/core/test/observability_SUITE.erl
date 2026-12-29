-module(observability_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([tracing/1, metrics/1]).
-export([log/2]).

all() ->
    [tracing, metrics].

init_per_suite(Config) ->
    ok = mfw_test:start(),
    Config.

end_per_suite(_Config) ->
    true = os:unsetenv("MFW_METRICS_TOKEN"),
    ok = mfw_test:stop().

log(#{msg := {report, #{event := event_published} = Report}}, #{config := Test}) ->
    Test ! {published, Report},
    ok;
log(_, _) ->
    ok.

tracing(_Config) ->
    ok = logger:add_handler(?MODULE, ?MODULE, #{config => self()}),
    Id = <<"rastreio-0000000001">>,
    ok = logger:set_process_metadata(#{request_id => Id}),
    ok = mfw_outbox:transaction(fun(Run) ->
        mfw_outbox:event(Run, <<"trace.checked">>, #{})
    end),
    receive
        {published, #{request_id := Id}} -> ok
    after 5000 -> ct:fail(not_published)
    end,
    ok = logger:remove_handler(?MODULE),
    Headers = [{"x-request-id", binary_to_list(Id)}],
    {ok, {_, Response, _}} = httpc:request(get, {url("/v1/health"), Headers}, [], []),
    ?assertEqual(binary_to_list(Id), proplists:get_value("x-request-id", Response)).

metrics(_Config) ->
    true = os:unsetenv("MFW_METRICS_TOKEN"),
    ?assertMatch({404, _}, scrape("segredo")),
    true = os:putenv("MFW_METRICS_TOKEN", "segredo"),
    ?assertMatch({404, _}, scrape("outro")),
    {200, Body} = scrape("segredo"),
    lists:foreach(fun(Series) -> ?assertNotEqual(nomatch, string:find(Body, Series)) end, [
        "mfw_http_requests_total{class=\"2xx\"}",
        "mfw_events_published_total",
        "mfw_dependency_up{name=\"mfw_mongo\"} 1",
        "mfw_outbox_pending ",
        ".core.dlq\"} 0"
    ]).

scrape(Token) ->
    Headers = [{"authorization", "Bearer " ++ Token}],
    {ok, {{_, Status, _}, _, Body}} = httpc:request(get, {url("/metrics"), Headers}, [], []),
    {Status, Body}.

url(Path) ->
    "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(mfw_http)) ++ Path.
