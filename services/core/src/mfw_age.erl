-module(mfw_age).

-export([years/1, adult/1, may_see_adult/1]).

-spec years(binary()) -> integer().
years(<<Y:4/binary, "-", M:2/binary, "-", D:2/binary>>) ->
    {{Year, Month, Day}, _} = calendar:universal_time(),
    Before = {Month, Day} < {binary_to_integer(M), binary_to_integer(D)},
    Year - binary_to_integer(Y) - case Before of true -> 1; false -> 0 end.

-spec adult(map()) -> boolean().
adult(#{<<"birthDate">> := Birth}) -> years(Birth) >= 18;
adult(_) -> false.

-spec may_see_adult(mfw_auth:session()) -> boolean().
may_see_adult(#{user := #{<<"adultOptIn">> := true} = User}) ->
    adult(User);
may_see_adult(_) ->
    false.
