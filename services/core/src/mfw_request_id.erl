-module(mfw_request_id).

-export([from/1]).

-spec from(cowboy_req:req()) -> binary().
from(Request) ->
    Received = cowboy_req:header(<<"x-request-id">>, Request, <<>>),
    case re:run(Received, <<"\\A[A-Za-z0-9_-]{8,64}\\z">>, [{capture, none}]) of
        match when is_binary(Received) -> Received;
        _ -> binary:encode_hex(crypto:strong_rand_bytes(16), lowercase)
    end.
