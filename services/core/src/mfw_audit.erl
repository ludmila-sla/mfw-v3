-module(mfw_audit).

-export([record/3]).

-spec record(binary(), binary(), map()) -> ok.
record(Actor, Action, Data) ->
    ok = mfw_db:insert(<<"audit">>, #{<<"_id">> => mfw_session:random_id(), <<"actor">> => Actor,
        <<"action">> => Action, <<"data">> => Data, <<"at">> => mfw_clock:now()}).
