-module(mfw_sms).

-export([send/2]).

-spec send(binary(), binary()) -> ok.
send(Phone, Code) ->
    <<"OK">> = mfw_redis:q(["SET", [<<"fake-sms:">>, Phone], Code, "EX", 600]),
    ok.
