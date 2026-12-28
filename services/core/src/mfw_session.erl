-module(mfw_session).

-export([create/1, from/1, delete/1, ttl/0, random_id/0]).

-define(TTL_SECONDS, 2592000).

-spec ttl() -> pos_integer().
ttl() ->
    ?TTL_SECONDS.

-spec random_id() -> binary().
random_id() ->
    base64:encode(crypto:strong_rand_bytes(16), #{mode => urlsafe, padding => false}).

-spec create(binary()) -> binary().
create(UserId) ->
    Token = base64:encode(crypto:strong_rand_bytes(32), #{mode => urlsafe, padding => false}),
    <<"OK">> = mfw_redis:q(["SET", key(Token), UserId, "EX", ?TTL_SECONDS]),
    Token.

-spec from(cowboy_req:req()) -> {ok, binary(), binary()} | error.
from(Request) ->
    case cowboy_req:header(<<"authorization">>, Request) of
        <<"Bearer ", Token/binary>> ->
            case mfw_redis:q(["GET", key(Token)]) of
                undefined -> error;
                UserId -> {ok, Token, UserId}
            end;
        _ ->
            error
    end.

-spec delete(binary()) -> ok.
delete(Token) ->
    _ = mfw_redis:q(["DEL", key(Token)]),
    ok.

key(Token) ->
    [<<"session:">>, binary:encode_hex(crypto:hash(sha256, Token))].
