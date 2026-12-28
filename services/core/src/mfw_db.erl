-module(mfw_db).

-export([aggregate/2, reset/0, find_one/2, find/3, insert/2, update/3, update_many/3, upsert/3, modify/3,
    modify/4, swap/3, take/2, insert_missing/2, delete/2, count/2, ensure_indexes/0]).

-define(MAX_DOCS, 5000).

-type filter() :: map().

-spec reset() -> ok.
reset() ->
    _ = persistent_term:erase(?MODULE),
    ok.

-spec find_one(binary(), filter()) -> map() | undefined.
find_one(Collection, Filter) ->
    case find(Collection, Filter, #{limit => 1}) of
        [Doc] -> Doc;
        [] -> undefined
    end.

-spec find(binary(), filter(), #{sort => tuple(), limit => pos_integer(), skip => non_neg_integer(),
    projection => map()}) -> [map()].
find(Collection, Filter, Options) ->
    Limit = maps:get(limit, Options, ?MAX_DOCS),
    Base = [<<"find">>, Collection, <<"filter">>, Filter, <<"limit">>, Limit,
        <<"batchSize">>, Limit, <<"singleBatch">>, true],
    Extra = lists:append([[atom_to_binary(Key), maps:get(Key, Options)]
        || Key <- [sort, skip, projection], maps:is_key(Key, Options)]),
    #{<<"cursor">> := #{<<"firstBatch">> := Docs}} = command(list_to_tuple(Base ++ Extra)),
    Docs.

-spec insert(binary(), map()) -> ok | duplicate.
insert(Collection, Doc) ->
    case command({<<"insert">>, Collection, <<"documents">>, [Doc]}) of
        #{<<"writeErrors">> := [#{<<"code">> := 11000} | _]} -> duplicate;
        #{<<"writeErrors">> := Errors} -> error({write_errors, Errors});
        _ -> ok
    end.

-spec update(binary(), filter(), map() | list()) -> non_neg_integer().
update(Collection, Filter, Update) ->
    write(Collection, #{<<"q">> => Filter, <<"u">> => Update}).

-spec update_many(binary(), filter(), map() | list()) -> non_neg_integer().
update_many(Collection, Filter, Update) ->
    write(Collection, #{<<"q">> => Filter, <<"u">> => Update, <<"multi">> => true}).

-spec upsert(binary(), filter(), map() | list()) -> non_neg_integer().
upsert(Collection, Filter, Update) ->
    write(Collection, #{<<"q">> => Filter, <<"u">> => Update, <<"upsert">> => true}).

write(Collection, Statement) ->
    case command({<<"update">>, Collection, <<"updates">>, [Statement]}) of
        #{<<"writeErrors">> := [#{<<"code">> := 11000} | _]} -> 0;
        #{<<"writeErrors">> := Errors} -> error({write_errors, Errors});
        #{<<"n">> := Count} -> Count
    end.

-spec modify(binary(), filter(), map() | list()) -> {ok, map()} | duplicate | not_matched.
modify(Collection, Filter, Update) ->
    modify(Collection, Filter, Update, false).

-spec modify(binary(), filter(), map() | list(), boolean()) ->
    {ok, map()} | duplicate | not_matched.
modify(Collection, Filter, Update, Upsert) ->
    Command = {<<"findAndModify">>, Collection, <<"query">>, Filter, <<"update">>, Update,
        <<"upsert">>, Upsert, <<"new">>, true},
    try command(Command) of
        #{<<"value">> := Doc} when is_map(Doc) -> {ok, Doc};
        _ -> not_matched
    catch
        error:{error, {op_msg_response, #{<<"code">> := 11000}}} -> duplicate
    end.

-spec swap(binary(), filter(), map()) -> map() | undefined.
swap(Collection, Filter, Update) ->
    Command = {<<"findAndModify">>, Collection, <<"query">>, Filter, <<"update">>, Update,
        <<"upsert">>, true, <<"new">>, false},
    try command(Command) of
        #{<<"value">> := Doc} when is_map(Doc) -> Doc;
        _ -> undefined
    catch
        error:{error, {op_msg_response, #{<<"code">> := 11000}}} -> swap(Collection, Filter, Update)
    end.

-spec take(binary(), filter()) -> map() | undefined.
take(Collection, Filter) ->
    case command({<<"findAndModify">>, Collection, <<"query">>, Filter, <<"remove">>, true}) of
        #{<<"value">> := Doc} when is_map(Doc) -> Doc;
        _ -> undefined
    end.

-spec insert_missing(binary(), [{binary(), map()}]) -> ok.
insert_missing(_Collection, []) ->
    ok;
insert_missing(Collection, Docs) ->
    Statements = [#{<<"q">> => #{<<"_id">> => Id}, <<"u">> => #{<<"$setOnInsert">> => Fields},
        <<"upsert">> => true} || {Id, Fields} <- Docs],
    Command = {<<"update">>, Collection, <<"updates">>, Statements, <<"ordered">>, false},
    case command(Command) of
        #{<<"writeErrors">> := Errors} ->
            [] = [Error || #{<<"code">> := Code} = Error <- Errors, Code =/= 11000],
            ok;
        _ ->
            ok
    end.

-spec aggregate(binary(), [map()]) -> [map()].
aggregate(Collection, Pipeline) ->
    ok = ensure_indexes(),
    Connection = mfw_dependency:connection(mfw_mongo),
    Command = {<<"aggregate">>, Collection, <<"pipeline">>, Pipeline, <<"cursor">>, #{}},
    try mfw_mongo_tx:command(Connection, Command) of
        #{<<"cursor">> := #{<<"firstBatch">> := Docs}} -> Docs
    catch
        exit:_ -> throw(unavailable)
    end.

-spec delete(binary(), filter()) -> non_neg_integer().
delete(Collection, Filter) ->
    Statement = #{<<"q">> => Filter, <<"limit">> => 0},
    #{<<"n">> := Count} = command({<<"delete">>, Collection, <<"deletes">>, [Statement]}),
    Count.

-spec count(binary(), filter()) -> non_neg_integer().
count(Collection, Filter) ->
    #{<<"n">> := N} = command({<<"count">>, Collection, <<"query">>, Filter}),
    N.

command(Command) ->
    ok = ensure_indexes(),
    run(Command).

run(Command) ->
    Connection = mfw_dependency:connection(mfw_mongo),
    try mc_worker_api:command(Connection, Command) of
        {true, Reply} -> Reply;
        {false, Reply} -> error({mongo, maps:get(<<"code">>, Reply, unknown)})
    catch
        exit:_ -> throw(unavailable)
    end.

-spec ensure_indexes() -> ok.
ensure_indexes() ->
    case persistent_term:get(?MODULE, false) of
        true ->
            ok;
        false ->
            lists:foreach(fun({Collection, Indexes}) ->
                _ = run({<<"createIndexes">>, Collection, <<"indexes">>, Indexes})
            end, mfw_indexes:all()),
            persistent_term:put(?MODULE, true)
    end.
