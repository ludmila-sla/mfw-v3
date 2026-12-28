-module(mfw_reply).

-export([stop/1, invalid/2, found/1]).

-spec stop(mfw_error:code()) -> no_return().
stop(Code) ->
    throw({reply, {error, Code}}).

-spec invalid(atom() | binary(), binary()) -> no_return().
invalid(Field, Message) ->
    throw({reply, {invalid, #{Field => Message}}}).

-spec found(undefined | T) -> T.
found(undefined) ->
    stop(not_found);
found(Value) ->
    Value.
