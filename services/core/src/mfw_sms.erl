-module(mfw_sms).

-export([send/2]).

-spec send(binary(), binary()) -> ok | unavailable.
send(Phone, Code) ->
    case persistent_term:get(mfw_config) of
        #{fake_sms := true} -> store(Phone, Code);
        _ -> unavailable
    end.

store(Phone, Code) ->
    <<"OK">> = mfw_redis:q(["SET", [<<"fake-sms:">>, Phone], Code, "EX", 600]),
    ok.
