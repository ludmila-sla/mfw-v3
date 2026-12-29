-module(fin_log_formatter).

-export([format/2]).

-define(DEPTH, 30).

-spec format(logger:log_event(), logger:formatter_config()) -> unicode:chardata().
format(#{level := Level, msg := Message, meta := #{time := Time} = Meta}, _Config) ->
    Base = #{
        time => unicode:characters_to_binary(
            calendar:system_time_to_rfc3339(Time, [{unit, microsecond}, {offset, "Z"}])
        ),
        level => Level
    },
    Context = maps:map(fun(_Key, Value) -> value(Value) end, maps:with([request_id], Meta)),
    Line = maps:merge(maps:merge(fields(Message), Context), Base),
    [json:encode(Line), $\n].

fields({report, Report}) ->
    maps:from_list([{key(Key), value(Value)} || {Key, Value} <- pairs(Report)]);
fields({string, Text}) ->
    #{message => text(Text)};
fields({Format, Arguments}) ->
    #{message => text(io_lib:format(Format, Arguments))}.

pairs(Report) when is_map(Report) -> maps:to_list(Report);
pairs(Report) -> maps:to_list(proplists:to_map(Report)).

key(Key) when is_atom(Key); is_binary(Key) -> Key;
key(Key) -> printed(Key).

value(Value) when is_number(Value); is_atom(Value) ->
    Value;
value(Value) when is_binary(Value) ->
    case unicode:characters_to_binary(Value) of
        Value -> Value;
        _ -> printed(Value)
    end;
value(Value) ->
    printed(Value).

printed(Term) ->
    text(io_lib:format("~0tP", [Term, ?DEPTH])).

text(Chardata) ->
    case unicode:characters_to_binary(Chardata) of
        Binary when is_binary(Binary) -> Binary;
        _ -> unicode:characters_to_binary(io_lib:format("~0p", [Chardata]))
    end.
