-module(mfw_page).

-export([run/4, time/1]).

-spec run(binary(), map(), binary(), cowboy_req:req()) -> {[map()], binary() | null}.
run(Collection, Filter, Field, Request) ->
    Limit = mfw_input:query_int(Request, <<"limit">>, {1, 100}, 20),
    Page =
        case mfw_input:query(Request, <<"cursor">>, 200) of
            undefined -> Filter;
            Cursor -> #{<<"$and">> => [Filter, after_cursor(Field, Cursor)]}
        end,
    Docs = mfw_db:find(Collection, Page,
        #{sort => {Field, -1, <<"_id">>, -1}, limit => Limit + 1}),
    case length(Docs) > Limit of
        true ->
            Kept = lists:sublist(Docs, Limit),
            #{<<"_id">> := Id, Field := Value} = lists:last(Kept),
            {Kept, base64:encode(iolist_to_binary(json:encode([Value, Id])),
                #{mode => urlsafe, padding => false})};
        false ->
            {Docs, null}
    end.

after_cursor(Field, Cursor) ->
    try json:decode(base64:decode(Cursor, #{mode => urlsafe, padding => false})) of
        [Value, Id] when (is_integer(Value) orelse is_binary(Value)), is_binary(Id) ->
            #{<<"$or">> => [
                #{Field => #{<<"$lt">> => Value}},
                #{Field => Value, <<"_id">> => #{<<"$lt">> => Id}}
            ]};
        _ ->
            mfw_reply:stop(validation_failed)
    catch
        error:_ -> mfw_reply:stop(validation_failed)
    end.

-spec time(integer()) -> binary().
time(Seconds) ->
    list_to_binary(calendar:system_time_to_rfc3339(Seconds, [{offset, "Z"}])).
