-module(account_SUITE).

-include_lib("common_test/include/ct.hrl").
-include_lib("stdlib/include/assert.hrl").
-include_lib("public_key/include/public_key.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1, init_per_testcase/2, end_per_testcase/2]).
-export([certs/3]).
-export([
    full_flow/1,
    invalid_google_tokens/1,
    login_not_configured/1,
    duplicate_login_is_one_account/1,
    wrong_and_expired_code/1,
    phone_taken_by_other_account/1,
    registration_rules/1,
    concurrent_username/1,
    rate_limits/1,
    requires_session/1,
    bad_tokens_do_not_block_valid_login/1,
    refused_sends_use_no_quota/1,
    phone_and_ip_limits/1,
    expirations/1,
    signed_birth_date_rejected/1,
    cached_keys_survive_outage/1,
    suspended_account_is_not_recreated/1,
    deleted_account_can_return/1,
    reinstating_a_purged_account_lifts_the_ban/1
]).

-define(CLIENT, <<"test-client">>).

all() ->
    [
        full_flow,
        invalid_google_tokens,
        login_not_configured,
        duplicate_login_is_one_account,
        wrong_and_expired_code,
        phone_taken_by_other_account,
        registration_rules,
        concurrent_username,
        rate_limits,
        requires_session,
        bad_tokens_do_not_block_valid_login,
        refused_sends_use_no_quota,
        phone_and_ip_limits,
        expirations,
        signed_birth_date_rejected,
        cached_keys_survive_outage,
        suspended_account_is_not_recreated,
        deleted_account_can_return,
        reinstating_a_purged_account_lifts_the_ban
    ].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(inets),
    {ok, _} = application:ensure_all_started(crypto),
    Key = public_key:generate_key({rsa, 2048, 65537}),
    persistent_term:put(test_jwks_key, Key),
    Root = ?config(priv_dir, Config),
    {ok, Server} = inets:start(httpd, [
        {port, 0}, {bind_address, {127, 0, 0, 1}}, {server_name, "jwks"},
        {server_root, Root}, {document_root, Root}, {modules, [mod_alias, mod_esi]}, {erl_script_alias, {"", [account_SUITE]}},
        {erl_script_nocache, true}
    ]),
    [{port, Port}] = httpd:info(Server, [port]),
    [{key, Key}, {jwks_url, "http://127.0.0.1:" ++ integer_to_list(Port) ++ "/account_SUITE/certs"} | Config].

end_per_suite(_Config) ->
    ok.

certs(SessionId, _Env, _Input) ->
    #'RSAPrivateKey'{modulus = N, publicExponent = E} = persistent_term:get(test_jwks_key),
    Body = json:encode(#{keys => [#{kty => <<"RSA">>, kid => <<"k1">>,
        n => b64(binary:encode_unsigned(N)), e => b64(binary:encode_unsigned(E))}]}),
    mod_esi:deliver(SessionId, ["Content-Type: application/json\r\n\r\n", binary_to_list(iolist_to_binary(Body))]).

init_per_testcase(Case, Config) ->
    Database = "mfw_test_" ++ integer_to_list(erlang:system_time(microsecond)),
    true = os:putenv("MFW_MONGO_DATABASE", Database),
    true = os:putenv("MFW_MONGO_PORT", "27018"),
    true = os:putenv("MFW_REDIS_PORT", "6380"),
    true = os:putenv("MFW_HTTP_PORT", "0"),
    Client = case Case of login_not_configured -> ""; _ -> binary_to_list(?CLIENT) end,
    true = os:putenv("MFW_GOOGLE_CLIENT_ID", Client),
    true = os:putenv("MFW_GOOGLE_JWKS_URL", ?config(jwks_url, Config)),
    {ok, _} = application:ensure_all_started(mfw_core),
    wait_ready(200),
    flush_redis(),
    [{database, Database} | Config].

end_per_testcase(_Case, _Config) ->
    {true, _} = mc_worker_api:command(mfw_dependency:connection(mfw_mongo), {<<"dropDatabase">>, 1}),
    flush_redis(),
    ok = application:stop(mfw_core),
    ok = mfw_test:drop_queues(list_to_binary(os:getenv("MFW_MONGO_DATABASE"))),
    true = os:unsetenv("MFW_MONGO_DATABASE"),
    true = os:unsetenv("MFW_GOOGLE_CLIENT_ID"),
    true = os:unsetenv("MFW_GOOGLE_JWKS_URL"),
    ok.

suspended_account_is_not_recreated(Config) ->
    Phone = <<"+5511933333333">>,
    Ana = active_account(Config, <<"ana">>, Phone),
    purge(Ana, #{<<"suspendedAt">> => mfw_clock:now()}),
    Accounts = mfw_db:count(<<"users">>, #{}),
    Id = sign(?config(key, Config), <<"k1">>, claims(<<"ana">>)),
    {403, #{<<"message">> := Refusal}} = post(none, "/v1/auth/google", #{idToken => Id}),
    ?assertMatch({_, _}, binary:match(Refusal, <<"suporte@mfw.local">>)),
    ?assertEqual(Accounts, mfw_db:count(<<"users">>, #{})),
    Bia = login(Config, <<"bia">>),
    {400, #{<<"fields">> := #{<<"phone">> := Blocked}}} =
        post(Bia, "/v1/me/phone", #{phone => Phone}),
    ?assertMatch({_, _}, binary:match(Blocked, <<"suporte@mfw.local">>)).

deleted_account_can_return(Config) ->
    Ana = active_account(Config, <<"ana">>, <<"+5511944444444">>),
    purge(Ana, #{}),
    Again = login(Config, <<"ana">>),
    ?assertMatch(#{<<"status">> := <<"pending">>}, me(Again)),
    ?assertEqual(0, mfw_db:count(<<"bans">>, #{})).

reinstating_a_purged_account_lifts_the_ban(Config) ->
    Ana = active_account(Config, <<"ana">>, <<"+5511955555555">>),
    purge(Ana, #{<<"suspendedAt">> => mfw_clock:now()}),
    ?assertEqual(2, mfw_db:count(<<"bans">>, #{})),
    ok = mfw_admin:reinstate(#{<<"_id">> => <<"equipe">>}, mfw_users:get(Ana)),
    ?assertEqual(0, mfw_db:count(<<"bans">>, #{})).

active_account(Config, Name, Phone) ->
    Token = login(Config, Name),
    ok = verify_phone(Token, Phone),
    {200, #{<<"id">> := Id}} = register_user(Token, Name),
    Id.

purge(Id, Extra) ->
    {ok, _} = mfw_users:set(Id, Extra#{<<"deleteAt">> => mfw_clock:now()}),
    ok = mfw_privacy:purge(),
    ?assertMatch(#{<<"status">> := <<"deleted">>}, mfw_users:get(Id)).

full_flow(Config) ->
    Token = login(Config, <<"ana">>),
    ?assertMatch(#{<<"status">> := <<"pending">>, <<"phoneVerified">> := false}, me(Token)),
    ?assertMatch({403, _}, register_user(Token, <<"ana">>)),
    ok = verify_phone(Token, <<"+5511911111111">>),
    ?assertMatch({200, #{<<"status">> := <<"active">>, <<"username">> := <<"ana">>,
        <<"roles">> := [<<"reader">>]}}, register_user(Token, <<"ana">>)),
    ?assertMatch({409, _}, register_user(Token, <<"outra">>)),
    ?assertMatch({409, _}, post(Token, "/v1/me/phone", #{phone => <<"+5511922222222">>})),
    ?assertMatch({204, _}, call(delete, Token, "/v1/auth/session", none)),
    ?assertMatch({401, _}, call(get, Token, "/v1/me", none)),
    Other = login(Config, <<"bia">>),
    ?assertMatch({200, _}, call(get, Other, "/v1/me/", none)).

invalid_google_tokens(Config) ->
    Key = ?config(key, Config),
    Other = public_key:generate_key({rsa, 2048, 65537}),
    Good = claims(<<"ana">>),
    Bad = [
        <<"lixo">>,
        sign(Other, <<"k1">>, Good),
        sign(Key, <<"desconhecida">>, Good),
        sign(Key, <<"k1">>, Good#{exp => erlang:system_time(second) - 1}),
        sign(Key, <<"k1">>, Good#{aud => <<"outro">>}),
        sign(Key, <<"k1">>, Good#{iss => <<"evil.example">>}),
        sign(Key, <<"k1">>, Good#{email_verified => false}),
        unsigned(Good)
    ],
    [?assertMatch({401, _}, post(none, "/v1/auth/google", #{idToken => T})) || T <- Bad],
    ?assertMatch({400, _}, post(none, "/v1/auth/google", #{})),
    ?assertMatch({400, _}, call(post, none, "/v1/auth/google", <<"{">>)),
    ?assertMatch({413, _}, post(none, "/v1/auth/google", #{idToken => binary:copy(<<"a">>, 20000)})).

login_not_configured(Config) ->
    Token = sign(?config(key, Config), <<"k1">>, claims(<<"ana">>)),
    ?assertMatch({503, _}, post(none, "/v1/auth/google", #{idToken => Token})).

duplicate_login_is_one_account(Config) ->
    Ids = parallel([fun() -> maps:get(<<"id">>, me(login(Config, <<"ana">>))) end || _ <- lists:seq(1, 8)]),
    ?assertEqual(1, length(lists:usort(Ids))).

wrong_and_expired_code(Config) ->
    Token = login(Config, <<"ana">>),
    Phone = <<"+5511911111111">>,
    ?assertMatch({400, #{<<"fields">> := #{<<"phone">> := _}}},
        post(Token, "/v1/me/phone", #{phone => <<"11 9999">>})),
    {204, _} = post(Token, "/v1/me/phone", #{phone => Phone}),
    Code = sms(Phone),
    Wrong = case Code of <<"000000">> -> <<"000001">>; _ -> <<"000000">> end,
    [?assertMatch({400, _}, verify(Token, Wrong)) || _ <- lists:seq(1, 5)],
    ?assertMatch({429, _}, verify(Token, Code)),
    {204, _} = post(Token, "/v1/me/phone", #{phone => Phone}),
    _ = mfw_redis:q(["DEL", ["phone-code:", maps:get(<<"id">>, me(Token))]]),
    ?assertMatch({400, _}, verify(Token, sms(Phone))).

phone_taken_by_other_account(Config) ->
    Phone = <<"+5511911111111">>,
    ok = verify_phone(login(Config, <<"ana">>), Phone),
    Token = login(Config, <<"bia">>),
    {204, _} = post(Token, "/v1/me/phone", #{phone => Phone}),
    ?assertMatch({409, _}, verify(Token, sms(Phone))),
    ?assertMatch(#{<<"phoneVerified">> := false}, me(Token)).

registration_rules(Config) ->
    Token = login(Config, <<"ana">>),
    ok = verify_phone(Token, <<"+5511911111111">>),
    Invalid = #{username => <<"A B">>, name => <<"  ">>, birthDate => <<"2999-02-30">>},
    {400, #{<<"fields">> := Fields}} = post(Token, "/v1/me/registration", Invalid),
    ?assertEqual([<<"birthDate">>, <<"name">>, <<"username">>], lists:sort(maps:keys(Fields))),
    ?assertMatch({400, _}, post(Token, "/v1/me/registration",
        Invalid#{username := <<"ana\n">>, name := <<"Ana">>, birthDate := <<"2000-01-01">>})).

concurrent_username(Config) ->
    Tokens = [login(Config, Name) || Name <- [<<"ana">>, <<"bia">>]],
    [ok = verify_phone(T, P) || {T, P} <- lists:zip(Tokens, [<<"+5511911111111">>, <<"+5511922222222">>])],
    Results = parallel([fun() -> element(1, register_user(T, <<"mesmo">>)) end || T <- Tokens]),
    ?assertEqual([200, 409], lists:sort(Results)).

rate_limits(Config) ->
    Token = login(Config, <<"ana">>),
    Send = fun() -> element(1, post(Token, "/v1/me/phone", #{phone => <<"+5511911111111">>})) end,
    ?assertEqual([204, 204, 204, 429], [Send() || _ <- lists:seq(1, 4)]),
    Login = fun() -> element(1, post(none, "/v1/auth/google", #{idToken => <<"x">>})) end,
    ?assertEqual(429, lists:last([Login() || _ <- lists:seq(1, 21)])).

requires_session(_Config) ->
    [?assertMatch({401, _}, call(Method, Token, Path, Body))
     || Token <- [none, <<"invalido">>],
        {Method, Path, Body} <- [
            {get, "/v1/me", none},
            {delete, "/v1/auth/session", none},
            {post, "/v1/me/phone", <<"{}">>},
            {post, "/v1/me/phone/verify", <<"{}">>},
            {post, "/v1/me/registration", <<"{}">>}
        ]].

bad_tokens_do_not_block_valid_login(Config) ->
    [post(none, "/v1/auth/google", #{idToken => <<"x">>}) || _ <- lists:seq(1, 21)],
    ?assert(is_binary(login(Config, <<"ana">>))).

refused_sends_use_no_quota(Config) ->
    Token = login(Config, <<"ana">>),
    Phone = <<"+5511911111111">>,
    <<"OK">> = mfw_redis:q(["SET", "rate:sms:ip:127.0.0.1", "10"]),
    [?assertMatch({429, _}, post(Token, "/v1/me/phone", #{phone => Phone})) || _ <- lists:seq(1, 3)],
    _ = mfw_redis:q(["DEL", "rate:sms:ip:127.0.0.1"]),
    ?assertMatch({204, _}, post(Token, "/v1/me/phone", #{phone => Phone})).

phone_and_ip_limits(Config) ->
    Phone = <<"+5511911111111">>,
    Send = fun(Token, Number) -> element(1, post(Token, "/v1/me/phone", #{phone => Number})) end,
    [Ana, Bia, Caio, Davi, Eva] = [login(Config, N)
        || N <- [<<"ana">>, <<"bia">>, <<"caio">>, <<"davi">>, <<"eva">>]],
    ?assertEqual(lists:duplicate(9, 204), [Send(T, Phone) || T <- [Ana, Bia, Caio], _ <- [1, 2, 3]]),
    ?assertEqual([204, 429], [Send(Davi, Phone), Send(Davi, Phone)]),
    ?assertEqual(429, Send(Eva, <<"+5511922222222">>)).

expirations(Config) ->
    Token = login(Config, <<"ana">>),
    {204, _} = post(Token, "/v1/me/phone", #{phone => <<"+5511911111111">>}),
    Id = maps:get(<<"id">>, me(Token)),
    CodeTtl = binary_to_integer(mfw_redis:q(["TTL", ["phone-code:", Id]])),
    ?assert(CodeTtl > 0 andalso CodeTtl =< 600),
    [Session] = mfw_redis:q(["KEYS", "session:*"]),
    SessionTtl = binary_to_integer(mfw_redis:q(["TTL", Session])),
    ?assert(SessionTtl > 0 andalso SessionTtl =< 2592000).

signed_birth_date_rejected(Config) ->
    Token = login(Config, <<"ana">>),
    ok = verify_phone(Token, <<"+5511911111111">>),
    ?assertMatch({400, #{<<"fields">> := #{<<"birthDate">> := _}}},
        post(Token, "/v1/me/registration",
            #{username => <<"ana">>, name => <<"Ana">>, birthDate => <<"2015-+1-+5">>})).

cached_keys_survive_outage(Config) ->
    _ = login(Config, <<"ana">>),
    {Keys, _, _} = persistent_term:get(mfw_google_keys),
    Old = erlang:monotonic_time(second) - 7200,
    persistent_term:put(mfw_google_keys, {Keys, Old, Old}),
    Settings = persistent_term:get(mfw_config),
    persistent_term:put(mfw_config, Settings#{google_jwks_url := "http://127.0.0.1:1/certs"}),
    ?assert(is_binary(login(Config, <<"ana">>))).

claims(Sub) ->
    #{iss => <<"https://accounts.google.com">>, aud => ?CLIENT, sub => Sub,
      email => <<Sub/binary, "@example.com">>, email_verified => true,
      exp => erlang:system_time(second) + 600}.

sign(Key, Kid, Claims) ->
    Input = input(#{alg => <<"RS256">>, kid => Kid}, Claims),
    <<Input/binary, ".", (b64(public_key:sign(Input, sha256, Key)))/binary>>.

unsigned(Claims) ->
    <<(input(#{alg => <<"none">>, kid => <<"k1">>}, Claims))/binary, ".">>.

input(Header, Claims) ->
    <<(b64(iolist_to_binary(json:encode(Header))))/binary, ".",
      (b64(iolist_to_binary(json:encode(Claims))))/binary>>.

b64(Data) ->
    base64:encode(Data, #{mode => urlsafe, padding => false}).

login(Config, Sub) ->
    Id = sign(?config(key, Config), <<"k1">>, claims(Sub)),
    {200, #{<<"token">> := Token}} = post(none, "/v1/auth/google", #{idToken => Id}),
    Token.

me(Token) ->
    {200, Account} = call(get, Token, "/v1/me", none),
    Account.

verify(Token, Code) ->
    post(Token, "/v1/me/phone/verify", #{code => Code}).

verify_phone(Token, Phone) ->
    {204, _} = post(Token, "/v1/me/phone", #{phone => Phone}),
    {200, _} = verify(Token, sms(Phone)),
    ok.

register_user(Token, Username) ->
    post(Token, "/v1/me/registration",
        #{username => Username, name => <<"Nome">>, birthDate => <<"2000-01-01">>}).

sms(Phone) ->
    mfw_redis:q(["GET", ["fake-sms:", Phone]]).

post(Token, Path, Body) ->
    call(post, Token, Path, iolist_to_binary(json:encode(Body))).

call(Method, Token, Path, Body) ->
    Url = "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(mfw_http)) ++ Path,
    Headers = [{"authorization", "Bearer " ++ binary_to_list(Token)} || Token =/= none],
    Request = case Body of
        none -> {Url, Headers};
        _ -> {Url, Headers, "application/json", Body}
    end,
    {ok, {{_, Status, _}, _, Response}} = httpc:request(Method, Request, [], [{body_format, binary}]),
    case Response of
        <<>> -> {Status, none};
        _ -> {Status, json:decode(Response)}
    end.

parallel(Funs) ->
    Owner = self(),
    Refs = [begin
        Ref = make_ref(),
        spawn_link(fun() -> Owner ! {Ref, Fun()} end),
        Ref
    end || Fun <- Funs],
    [receive {Ref, Result} -> Result after 10000 -> error(timeout) end || Ref <- Refs].

wait_ready(0) ->
    error(not_ready);
wait_ready(Attempts) ->
    case mfw_health:check() of
        ok -> ok;
        _ -> timer:sleep(50), wait_ready(Attempts - 1)
    end.

flush_redis() ->
    Keys = lists:append([mfw_redis:q(["KEYS", P]) || P <- ["rate:*", "session:*", "phone-code:*", "fake-sms:*"]]),
    _ = [mfw_redis:q(["DEL", K]) || K <- Keys],
    ok.
