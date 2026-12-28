-module(mfw_input).

-export([body/2, body/3, query_int/4, query/3, matches/2, is_id/1]).

-define(MAX_BODY, 16384).

-type rule() ::
    {text, non_neg_integer(), pos_integer()}
    | {string, pos_integer()}
    | {pattern, string(), pos_integer()}
    | {int, integer(), integer()}
    | boolean
    | {enum, [binary()]}
    | {list, rule(), pos_integer()}
    | {object, #{binary() => rule()}}
    | {optional, rule()}.

-export_type([rule/0]).

-spec body(cowboy_req:req(), #{binary() => rule()}) -> #{binary() => term()}.
body(Request, Spec) ->
    body(Request, Spec, ?MAX_BODY).

-spec body(cowboy_req:req(), #{binary() => rule()}, pos_integer()) -> #{binary() => term()}.
body(Request, Spec, Max) ->
    case cowboy_req:read_body(Request, #{length => Max, period => 5000}) of
        {ok, Body, _} when byte_size(Body) =< Max -> object(decode(Body), Spec);
        _ -> throw({reply, {error, validation_failed, 413}})
    end.

decode(Body) ->
    try
        json:decode(Body)
    catch
        error:_ -> throw({reply, {error, validation_failed}})
    end.

object(Json, Spec) when is_map(Json) ->
    {Values, Errors} = maps:fold(fun(Key, Rule, Acc) -> field(Key, Rule, Json, Acc) end, {#{}, #{}}, Spec),
    case map_size(Errors) of
        0 -> Values;
        _ -> throw({reply, {invalid, Errors}})
    end;
object(_Json, _Spec) ->
    throw({reply, {error, validation_failed}}).

field(Key, {optional, Rule}, Json, Acc) ->
    case maps:is_key(Key, Json) of
        true -> field(Key, Rule, Json, Acc);
        false -> Acc
    end;
field(Key, Rule, Json, {Values, Errors}) ->
    case maps:find(Key, Json) of
        error ->
            {Values, Errors#{Key => <<"Obrigatório"/utf8>>}};
        {ok, Raw} ->
            case value(Rule, Raw) of
                {ok, Value} -> {Values#{Key => Value}, Errors};
                error -> {Values, Errors#{Key => <<"Valor inválido"/utf8>>}}
            end
    end.

value({text, Min, Max}, Value) when is_binary(Value), byte_size(Value) =< Max * 8 ->
    Trimmed = string:trim(Value),
    Length = string:length(Trimmed),
    case Length >= Min andalso Length =< Max of
        true -> {ok, Trimmed};
        false -> error
    end;
value({string, Max}, Value) when is_binary(Value), byte_size(Value) =< Max ->
    {ok, Value};
value({pattern, Pattern, Max}, Value) when is_binary(Value), byte_size(Value) =< Max ->
    case matches(Value, Pattern) of
        true -> {ok, Value};
        false -> error
    end;
value({int, Min, Max}, Value) when is_integer(Value), Value >= Min, Value =< Max ->
    {ok, Value};
value(boolean, Value) when is_boolean(Value) ->
    {ok, Value};
value({enum, Options}, Value) ->
    case lists:member(Value, Options) of
        true -> {ok, Value};
        false -> error
    end;
value({list, Rule, Max}, Values) when is_list(Values), length(Values) =< Max ->
    Checked = [value(Rule, Value) || Value <- Values],
    case lists:member(error, Checked) of
        true -> error;
        false -> {ok, [Value || {ok, Value} <- Checked]}
    end;
value({object, Spec}, Value) when is_map(Value) ->
    {Values, Errors} = maps:fold(fun(Key, Rule, Acc) -> field(Key, Rule, Value, Acc) end, {#{}, #{}}, Spec),
    case map_size(Errors) of
        0 -> {ok, Values};
        _ -> error
    end;
value(_Rule, _Value) ->
    error.

-spec query(cowboy_req:req(), binary(), pos_integer()) -> binary() | undefined.
query(Request, Name, Max) ->
    case lists:keyfind(Name, 1, cowboy_req:parse_qs(Request)) of
        {_, Value} when is_binary(Value), byte_size(Value) =< Max, Value =/= <<>> -> Value;
        {_, <<>>} -> undefined;
        false -> undefined;
        _ -> throw({reply, {error, validation_failed}})
    end.

-spec query_int(cowboy_req:req(), binary(), {integer(), integer()}, integer()) -> integer().
query_int(Request, Name, {Min, Max}, Default) ->
    case query(Request, Name, 12) of
        undefined ->
            Default;
        Value ->
            case string:to_integer(Value) of
                {Int, <<>>} when Int >= Min, Int =< Max -> Int;
                _ -> throw({reply, {error, validation_failed}})
            end
    end.

-spec matches(binary(), string()) -> boolean().
matches(Value, Pattern) ->
    re:run(Value, Pattern, [{capture, none}, dollar_endonly]) =:= match.

-spec is_id(term()) -> boolean().
is_id(Value) ->
    is_binary(Value) andalso byte_size(Value) =< 64 andalso matches(Value, "^[A-Za-z0-9_-]+$").
