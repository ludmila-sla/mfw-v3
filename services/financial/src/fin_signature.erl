-module(fin_signature).

-export([sign/3, verify/4]).

-define(TOLERANCE_SECONDS, 300).

-spec sign(binary(), integer(), binary()) -> binary().
sign(Secret, Time, Body) ->
    Stamp = integer_to_binary(Time),
    Mac = binary:encode_hex(crypto:mac(hmac, sha256, Secret, [Stamp, $., Body]), lowercase),
    <<"t=", Stamp/binary, ",v1=", Mac/binary>>.

-spec verify(binary(), binary() | undefined, binary(), integer()) -> boolean().
verify(<<>>, _, _, _) ->
    false;
verify(_, undefined, _, _) ->
    false;
verify(Secret, <<"t=", Rest/binary>> = Header, Body, Now) ->
    case string:to_integer(Rest) of
        {Time, _} when is_integer(Time), abs(Now - Time) =< ?TOLERANCE_SECONDS ->
            Expected = sign(Secret, Time, Body),
            byte_size(Expected) =:= byte_size(Header)
                andalso crypto:hash_equals(Expected, Header);
        _ ->
            false
    end;
verify(_, _, _, _) ->
    false.
