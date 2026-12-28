-module(mfw_google).

-include_lib("public_key/include/public_key.hrl").

-export([verify/1, reset/0]).

-define(CACHE_SECONDS, 3600).
-define(REFETCH_SECONDS, 60).
-define(HTTP_MS, 3000).

-type identity() :: #{sub := binary(), email := binary()}.

-spec reset() -> ok.
reset() ->
    _ = persistent_term:erase(mfw_google_keys),
    ok.

-spec verify(binary()) -> {ok, identity()} | {error, invalid | unavailable}.
verify(Token) ->
    case persistent_term:get(mfw_config) of
        #{google_client_id := <<>>} -> {error, unavailable};
        #{google_client_id := ClientId, google_jwks_url := Url} -> verify(Token, ClientId, Url)
    end.

verify(Token, ClientId, Url) ->
    try
        [Header64, Payload64, Signature64] = binary:split(Token, <<".">>, [global]),
        #{<<"alg">> := <<"RS256">>, <<"kid">> := Kid} = part(Header64),
        {Header64, Payload64, decode(Signature64), Kid, part(Payload64)}
    of
        {Header, Payload, Signature, KeyId, Claims} ->
            case key(KeyId, Url) of
                {ok, Key} ->
                    Signed = <<Header/binary, ".", Payload/binary>>,
                    case public_key:verify(Signed, sha256, Signature, Key) of
                        true -> claims(Claims, ClientId);
                        false -> {error, invalid}
                    end;
                Error ->
                    Error
            end
    catch
        error:_ -> {error, invalid}
    end.

claims(
    #{
        <<"iss">> := Issuer,
        <<"aud">> := ClientId,
        <<"exp">> := Expires,
        <<"sub">> := Sub,
        <<"email">> := Email,
        <<"email_verified">> := true
    },
    ClientId
) when is_integer(Expires), is_binary(Sub), is_binary(Email) ->
    Trusted = lists:member(Issuer, [<<"accounts.google.com">>, <<"https://accounts.google.com">>]),
    case Trusted andalso Expires > erlang:system_time(second) of
        true -> {ok, #{sub => Sub, email => Email}};
        false -> {error, invalid}
    end;
claims(_Claims, _ClientId) ->
    {error, invalid}.

part(Encoded) ->
    json:decode(decode(Encoded)).

decode(Encoded) ->
    base64:decode(Encoded, #{mode => urlsafe, padding => false}).

key(Kid, Url) ->
    Now = erlang:monotonic_time(second),
    case persistent_term:get(mfw_google_keys, {#{}, never, never}) of
        {#{Kid := Key}, Fetched, _} when is_integer(Fetched), Now - Fetched < ?CACHE_SECONDS ->
            {ok, Key};
        {Keys, Fetched, Tried} when is_integer(Tried), Now - Tried < ?REFETCH_SECONDS ->
            cached(Kid, Keys, Fetched =:= Tried);
        {Keys, Fetched, _} ->
            case fetch(Url) of
                {ok, New} ->
                    ok = persistent_term:put(mfw_google_keys, {New, Now, Now}),
                    cached(Kid, New, true);
                error ->
                    ok = persistent_term:put(mfw_google_keys, {Keys, Fetched, Now}),
                    cached(Kid, Keys, false)
            end
    end.

cached(Kid, Keys, Current) ->
    case Keys of
        #{Kid := Key} -> {ok, Key};
        _ when Current -> {error, invalid};
        _ -> {error, unavailable}
    end.

fetch(Url) ->
    Tls = [
        {verify, verify_peer},
        {cacerts, public_key:cacerts_get()},
        {customize_hostname_check, [
            {match_fun, public_key:pkix_verify_hostname_match_fun(https)}
        ]}
    ],
    Http = [{timeout, ?HTTP_MS}, {connect_timeout, ?HTTP_MS}, {ssl, Tls}],
    case httpc:request(get, {Url, []}, Http, [{body_format, binary}]) of
        {ok, {{_, 200, _}, _, Body}} ->
            #{<<"keys">> := Keys} = json:decode(Body),
            {ok, maps:from_list([public(K) || #{<<"kty">> := <<"RSA">>} = K <- Keys])};
        _ ->
            error
    end.

public(#{<<"kid">> := Kid, <<"n">> := N, <<"e">> := E}) ->
    {Kid, #'RSAPublicKey'{
        modulus = binary:decode_unsigned(decode(N)),
        publicExponent = binary:decode_unsigned(decode(E))
    }}.
