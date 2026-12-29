-module(mfw_account).

-export([login/1, view/1, request_code/3, verify_phone/2, register/4]).

-define(CODE_SECONDS, 600).
-define(MAX_ATTEMPTS, 5).
-define(STORE_SCRIPT,
    "redis.call('DEL', KEYS[1]) "
    "redis.call('HSET', KEYS[1], 'phone', ARGV[1], 'hash', ARGV[2], 'attempts', 0) "
    "return redis.call('EXPIRE', KEYS[1], ARGV[3])"
).
-define(ATTEMPT_SCRIPT,
    "if redis.call('EXISTS', KEYS[1]) == 0 then return -1 end "
    "return redis.call('HINCRBY', KEYS[1], 'attempts', 1)"
).

-spec login(binary()) -> mfw_handler:result().
login(IdToken) ->
    case mfw_google:verify(IdToken) of
        {ok, #{sub := Sub, email := Email}} ->
            case mfw_bans:banned(google, Sub) andalso not mfw_users:registered(Sub) of
                true -> {denied, barred(<<"Este cadastro não é permitido."/utf8>>)};
                false -> open_session(mfw_users:find_or_create(Sub, Email))
            end;
        {error, invalid} ->
            {error, unauthenticated};
        {error, unavailable} ->
            {error, internal, 503}
    end.

open_session(#{<<"_id">> := UserId} = User) ->
    Token = mfw_session:create(UserId),
    {ok, #{token => Token, expiresIn => mfw_session:ttl(), account => view(User)}}.

barred(Reason) ->
    #{support_email := Email} = persistent_term:get(mfw_config),
    <<Reason/binary, " Se acha que erramos, escreva para ", Email/binary, ".">>.

-spec request_code(map(), binary(), binary()) -> mfw_handler:result().
request_code(#{<<"_id">> := UserId} = User, Phone, Ip) ->
    case {mfw_input:matches(Phone, "^\\+[1-9][0-9]{9,14}$"), User} of
        {_, #{<<"phone">> := _}} ->
            {error, conflict};
        {false, _} ->
            {invalid, #{phone => <<"Use o formato internacional, como +5511999999999"/utf8>>}};
        {true, _} ->
            mfw_bans:banned(phone, Phone) andalso
                mfw_reply:invalid(phone, barred(<<"Este número não pode ser usado."/utf8>>)),
            Limits = [
                {[<<"sms:user:">>, UserId], 3, 600},
                {[<<"sms:pair:">>, UserId, <<":">>, Phone], 3, 86400},
                {[<<"sms:phone:">>, Phone], 10, 86400},
                {[<<"sms:ip:">>, Ip], 10, 600}
            ],
            case mfw_rate:allow(Limits) of
                true -> send_code(UserId, Phone);
                false -> {error, rate_limited}
            end
    end.

send_code(UserId, Phone) ->
    <<Number:32>> = crypto:strong_rand_bytes(4),
    Code = iolist_to_binary(io_lib:format("~6..0b", [Number rem 1000000])),
    <<"1">> = mfw_redis:q(
        ["EVAL", ?STORE_SCRIPT, 1, code_key(UserId), Phone, digest(Code), ?CODE_SECONDS]
    ),
    case mfw_sms:send(Phone, Code) of
        ok -> no_content;
        unavailable -> {error, internal, 503}
    end.

-spec verify_phone(binary(), binary()) -> mfw_handler:result().
verify_phone(UserId, Code) ->
    Key = code_key(UserId),
    case mfw_redis:q(["HMGET", Key, "phone", "hash"]) of
        [Phone, Hash] when is_binary(Phone), is_binary(Hash) ->
            Attempts = binary_to_integer(mfw_redis:q(["EVAL", ?ATTEMPT_SCRIPT, 1, Key])),
            check_code(UserId, Phone, Attempts, crypto:hash(sha256, Code) =:= binary:decode_hex(Hash));
        _ ->
            wrong_code()
    end.

check_code(_UserId, _Phone, Attempts, _Matches) when Attempts < 0 ->
    wrong_code();
check_code(_UserId, _Phone, Attempts, _Matches) when Attempts > ?MAX_ATTEMPTS ->
    {error, rate_limited};
check_code(_UserId, _Phone, _Attempts, false) ->
    wrong_code();
check_code(UserId, Phone, _Attempts, true) ->
    case mfw_redis:q(["DEL", code_key(UserId)]) of
        <<"1">> ->
            case mfw_users:set_phone(UserId, Phone) of
                {ok, User} -> {ok, view(User)};
                _ -> {error, conflict}
            end;
        _ ->
            wrong_code()
    end.

wrong_code() ->
    {invalid, #{code => <<"Código inválido ou expirado"/utf8>>}}.

-spec register(binary(), binary(), binary(), binary()) -> mfw_handler:result().
register(UserId, Username, Name0, BirthDate) ->
    Name = string:trim(Name0),
    Checks = [
        {username,
            byte_size(Username) >= 3 andalso byte_size(Username) =< 40 andalso
                mfw_input:matches(Username, "^[a-z0-9]+([._-][a-z0-9]+)*$"),
            <<"Use de 3 a 40 letras minúsculas, números, ponto, hífen ou sublinhado"/utf8>>},
        {name, Name =/= <<>> andalso string:length(Name) =< 80, <<"Informe até 80 caracteres"/utf8>>},
        {birthDate, valid_birth_date(BirthDate), <<"Data inválida"/utf8>>},
        {birthDate, not valid_birth_date(BirthDate) orelse mfw_age:years(BirthDate) >= 13,
            <<"É preciso ter pelo menos 13 anos"/utf8>>}
    ],
    case maps:from_list([{Field, Message} || {Field, false, Message} <- Checks]) of
        Errors when map_size(Errors) > 0 ->
            {invalid, Errors};
        _ ->
            activate(UserId, #{<<"username">> => Username, <<"name">> => Name,
                <<"birthDate">> => BirthDate})
    end.

activate(UserId, Profile) ->
    #{<<"googleSub">> := Sub} = mfw_users:get(UserId),
    mfw_bans:banned(google, Sub) andalso
        mfw_reply:deny(barred(<<"Este cadastro não é permitido."/utf8>>)),
    case mfw_users:activate(UserId, Profile) of
        {ok, User} ->
            {ok, view(User)};
        duplicate ->
            {error, conflict};
        not_matched ->
            case mfw_users:get(UserId) of
                #{<<"status">> := <<"pending">>} -> {error, forbidden};
                _ -> {error, conflict}
            end
    end.

valid_birth_date(Value) ->
    mfw_input:matches(Value, "^[0-9]{4}-[0-9]{2}-[0-9]{2}$") andalso real_past_date(Value).

real_past_date(<<Y:4/binary, "-", M:2/binary, "-", D:2/binary>>) ->
    try {binary_to_integer(Y), binary_to_integer(M), binary_to_integer(D)} of
        {Year, _, _} = Date ->
            {Today, _} = calendar:universal_time(),
            calendar:valid_date(Date) andalso Date =< Today andalso Year >= element(1, Today) - 120
    catch
        error:badarg -> false
    end.

-spec view(map()) -> map().
view(#{<<"_id">> := Id, <<"email">> := Email, <<"roles">> := Roles, <<"status">> := Status} = User) ->
    #{
        id => Id,
        email => Email,
        roles => Roles,
        status => Status,
        phoneVerified => maps:is_key(<<"phone">>, User),
        suspended => maps:is_key(<<"suspendedAt">>, User),
        username => maps:get(<<"username">>, User, null),
        name => maps:get(<<"name">>, User, null),
        adultEligible => mfw_age:adult(User),
        adultContent => mfw_age:adult(User) andalso maps:get(<<"adultOptIn">>, User, false),
        premiumUntil => mfw_premium:until(User),
        deleteAt => deletion(User)
    }.

deletion(#{<<"deleteAt">> := At}) ->
    mfw_page:time(At);
deletion(_) ->
    null.

code_key(UserId) ->
    [<<"phone-code:">>, UserId].

digest(Code) ->
    binary:encode_hex(crypto:hash(sha256, Code)).
