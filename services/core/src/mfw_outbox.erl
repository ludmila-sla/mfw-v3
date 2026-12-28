-module(mfw_outbox).

-export([transaction/1, event/3, once/5, pending/1, sent/1, purge/0]).

-define(COLLECTION, <<"outbox">>).
-define(ATTEMPTS, 3).
-define(RETENTION_MS, 7 * 24 * 60 * 60 * 1000).

-type run() :: fun((tuple()) -> map()).

-export_type([run/0]).

-spec transaction(fun((run()) -> Result)) -> Result.
transaction(Fun) ->
    ok = mfw_db:ensure_indexes(),
    attempt(Fun, ?ATTEMPTS).

attempt(Fun, Attempts) ->
    case mfw_mongo_tx:transaction(mfw_dependency:connection(mfw_mongo), Fun) of
        {ok, Result} -> Result;
        {error, {throw, Reason}} -> throw(Reason);
        {error, {commit_unknown, _}} -> throw(unavailable);
        {error, _} when Attempts > 1 -> timer:sleep(20), attempt(Fun, Attempts - 1);
        {error, Reason} -> error({transaction, Reason})
    end.

-spec event(run(), binary(), map()) -> ok.
event(Run, Type, Data) ->
    Id = uuid(),
    Now = mfw_clock:now_ms(),
    Doc = #{<<"_id">> => Id, <<"type">> => Type, <<"version">> => 1, <<"occurredAt">> => Now,
        <<"correlationId">> => correlation(Id), <<"data">> => Data, <<"sent">> => false},
    #{<<"n">> := 1} = Run({<<"insert">>, ?COLLECTION, <<"documents">>, [Doc]}),
    ok.

-spec once(binary(), binary(), map(), binary(), map()) -> ok | duplicate.
once(Collection, Id, Fields, Type, Data) ->
    Statement = #{<<"q">> => #{<<"_id">> => Id}, <<"u">> => #{<<"$setOnInsert">> => Fields},
        <<"upsert">> => true},
    transaction(fun(Run) ->
        case Run({<<"update">>, Collection, <<"updates">>, [Statement]}) of
            #{<<"upserted">> := [_ | _]} -> event(Run, Type, Data);
            _ -> duplicate
        end
    end).

-spec pending(pos_integer()) -> [map()].
pending(Limit) ->
    mfw_db:find(?COLLECTION, #{<<"sent">> => false},
        #{sort => {<<"occurredAt">>, 1}, limit => Limit}).

-spec sent(binary()) -> ok.
sent(Id) ->
    _ = mfw_db:update(?COLLECTION, #{<<"_id">> => Id},
        #{<<"$set">> => #{<<"sent">> => true}}),
    ok.

-spec purge() -> ok.
purge() ->
    Before = mfw_clock:now_ms() - ?RETENTION_MS,
    _ = mfw_db:delete(?COLLECTION,
        #{<<"sent">> => true, <<"occurredAt">> => #{<<"$lt">> => Before}}),
    ok.

correlation(Default) ->
    case logger:get_process_metadata() of
        #{request_id := Id} -> Id;
        _ -> Default
    end.

uuid() ->
    <<A:32, B:16, _:4, C:12, _:2, D:14, E:48>> = crypto:strong_rand_bytes(16),
    iolist_to_binary(io_lib:format("~8.16.0b-~4.16.0b-4~3.16.0b-~4.16.0b-~12.16.0b",
        [A, B, C, 16#8000 bor D, E])).
