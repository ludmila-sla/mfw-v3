-module(mfw_mongo_tx).

-record(op_msg_command, {database, command_doc}).

-export([transaction/2, command/2]).

-define(FIRST_INT64_TXN, 16#100000000).
-define(STARTED, 1).
-define(FAILED, 2).

-type run() :: fun((tuple()) -> map()).

-spec command(pid(), tuple()) -> map().
command(Conn, Command) ->
    send(Conn, undefined, bson:fields(Command)).

-spec transaction(pid(), fun((run()) -> Result)) -> {ok, Result} | {error, term()}.
transaction(Conn, Fun) ->
    Session = [
        {<<"lsid">>, {<<"id">>, {bin, uuid, uuid4()}}},
        {<<"txnNumber">>, ?FIRST_INT64_TXN},
        {<<"autocommit">>, false}
    ],
    Flags = atomics:new(2, []),
    Run = fun(Command) -> run(Conn, Command, Session, Flags) end,
    try Fun(Run) of
        Result -> conclude(Conn, Session, Flags, Result)
    catch
        Class:Reason ->
            abort(Conn, Session, Flags),
            {error, {Class, Reason}}
    end.

conclude(Conn, Session, Flags, Result) ->
    case atomics:get(Flags, ?FAILED) of
        0 ->
            commit(Conn, Session, Flags, Result);
        1 ->
            abort(Conn, Session, Flags),
            {error, {aborted, command_failed}}
    end.

commit(Conn, Session, Flags, Result) ->
    try finish(Conn, <<"commitTransaction">>, Session, Flags) of
        #{<<"writeConcernError">> := Error} ->
            {error, {commit_unknown, {error, {write_concern, Error}}}};
        _ ->
            {ok, Result}
    catch
        Class:Reason -> {error, {commit_unknown, {Class, Reason}}}
    end.

run(Conn, Command, Session, Flags) ->
    Start =
        case atomics:exchange(Flags, ?STARTED, 1) of
            0 -> [{<<"startTransaction">>, true}];
            1 -> []
        end,
    try send(Conn, undefined, bson:fields(Command) ++ Session ++ Start) of
        #{<<"writeErrors">> := Errors} ->
            atomics:put(Flags, ?FAILED, 1),
            error({write_errors, Errors});
        Reply ->
            Reply
    catch
        Class:Reason:Stacktrace ->
            atomics:put(Flags, ?FAILED, 1),
            erlang:raise(Class, Reason, Stacktrace)
    end.

send(Conn, Database, Fields) ->
    mc_connection_man:op_msg_raw_result(
        Conn, #op_msg_command{database = Database, command_doc = Fields}
    ).

finish(Conn, Name, Session, Flags) ->
    case atomics:get(Flags, ?STARTED) of
        0 -> #{};
        1 -> send(Conn, <<"admin">>, [{Name, 1} | Session])
    end.

abort(Conn, Session, Flags) ->
    try finish(Conn, <<"abortTransaction">>, Session, Flags) of
        _ -> ok
    catch
        _:_ -> ok
    end.

uuid4() ->
    <<A:48, _:4, B:12, _:2, C:62>> = crypto:strong_rand_bytes(16),
    <<A:48, 4:4, B:12, 2:2, C:62>>.
