-module(mfw_test).

-include_lib("stdlib/include/assert.hrl").

-include_lib("amqp_client/include/amqp_client.hrl").

-export([start/0, stop/0, wait_until/1, drop_queues/1, user/1, user/2, get/2, post/3, put/3, delete/2, request/4]).

start() ->
    Database = "mfw_test_" ++ integer_to_list(erlang:system_time(microsecond)),
    true = os:putenv("MFW_MONGO_DATABASE", Database),
    true = os:putenv("MFW_HTTP_PORT", "0"),
    true = os:putenv("MFW_MONGO_PORT", "27018"),
    true = os:putenv("MFW_REDIS_PORT", "6380"),
    true = os:putenv("MFW_OUTBOX_INTERVAL_MS", "50"),
    {ok, _} = application:ensure_all_started(inets),
    {ok, _} = application:ensure_all_started(mfw_core),
    wait(200),
    <<"OK">> = mfw_redis:q(["FLUSHDB"]),
    ok.

wait_until(Check) ->
    wait_until(Check, 200).

wait_until(Check, Attempts) ->
    case Check() of
        true -> ok;
        false when Attempts > 0 -> timer:sleep(50), wait_until(Check, Attempts - 1)
    end.

stop() ->
    Database = list_to_binary(os:getenv("MFW_MONGO_DATABASE")),
    ok = supervisor:terminate_child(mfw_core_sup, mfw_relay),
    ok = supervisor:terminate_child(mfw_core_sup, mfw_consumer),
    {true, _} = mc_worker_api:command(mfw_dependency:connection(mfw_mongo), {<<"dropDatabase">>, 1}),
    ok = application:stop(mfw_core),
    drop_queues(Database).

drop_queues(Database) ->
    {ok, Connection} = amqp_connection:start(#amqp_params_network{port = 5673}),
    {ok, Channel} = amqp_connection:open_channel(Connection),
    ok = mfw_broker:remove(Channel, mfw_broker:names(Database)),
    ok = amqp_connection:close(Connection).

wait(0) ->
    error(dependencies_down);
wait(Attempts) ->
    case mfw_health:check() of
        ok -> ok;
        _ -> timer:sleep(50), wait(Attempts - 1)
    end.

user(Username) ->
    user(Username, #{}).

user(Username, Extra) ->
    User = mfw_users:find_or_create(<<"sub-", Username/binary>>, <<Username/binary, "@example.com">>),
    Id = maps:get(<<"_id">>, User),
    {ok, _} = mfw_users:set(Id, maps:merge(#{
        <<"status">> => <<"active">>,
        <<"username">> => Username,
        <<"name">> => Username,
        <<"birthDate">> => <<"1990-01-01">>
    }, Extra)),
    #{id => Id, username => Username, token => mfw_session:create(Id)}.

get(Who, Path) -> request(get, Who, Path, none).
post(Who, Path, Body) -> request(post, Who, Path, Body).
put(Who, Path, Body) -> request(put, Who, Path, Body).
delete(Who, Path) -> request(delete, Who, Path, none).

request(Method, Who, Path, Body) ->
    Url = "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(mfw_http)) ++ "/v1" ++
        unicode:characters_to_list(Path),
    Headers =
        case Who of
            anonymous -> [];
            #{token := Token} -> [{"authorization", "Bearer " ++ binary_to_list(Token)}]
        end,
    Request =
        case Body of
            none when Method =:= get; Method =:= delete -> {Url, Headers};
            none -> {Url, Headers, "application/json", <<"{}">>};
            _ -> {Url, Headers, "application/json", iolist_to_binary(json:encode(Body))}
        end,
    {ok, {{_, Status, _}, _, Response}} =
        httpc:request(Method, Request, [{timeout, 15000}], [{body_format, binary}]),
    case Response of
        <<>> -> {Status, #{}};
        _ -> {Status, json:decode(Response)}
    end.
