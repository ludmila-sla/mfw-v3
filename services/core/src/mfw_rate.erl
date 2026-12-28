-module(mfw_rate).

-export([allow/1]).

-define(SCRIPT,
    "for i, key in ipairs(KEYS) do "
    "if tonumber(redis.call('GET', key) or '0') >= tonumber(ARGV[i * 2 - 1]) then return 0 end "
    "end "
    "for i, key in ipairs(KEYS) do "
    "if redis.call('INCR', key) == 1 then redis.call('EXPIRE', key, ARGV[i * 2]) end "
    "end "
    "return 1"
).

-spec allow([{iodata(), pos_integer(), pos_integer()}]) -> boolean().
allow(Limits) ->
    Keys = [[<<"rate:">>, Key] || {Key, _, _} <- Limits],
    Arguments = lists:append([[Limit, Seconds] || {_, Limit, Seconds} <- Limits]),
    mfw_redis:q(["EVAL", ?SCRIPT, length(Keys)] ++ Keys ++ Arguments) =:= <<"1">>.
