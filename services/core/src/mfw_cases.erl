-module(mfw_cases).

-export([open/3, mine/1, respond/3, appeal/3, queue/0, decide/3, decide_appeal/3, purge/0]).

-define(COLLECTION, <<"cases">>).
-define(DAY, 86400).
-define(RESPONSE_SECONDS, (7 * ?DAY)).
-define(APPEAL_SECONDS, (10 * ?DAY)).

-spec open(binary(), map(), binary()) -> ok.
open(Actor, #{<<"_id">> := ReportId, <<"targetId">> := BookId, <<"targetOwnerId">> := Accused,
        <<"details">> := Details}, Note) ->
    #{<<"slug">> := Slug, <<"title">> := Title} =
        mfw_reply:found(mfw_db:find_one(<<"books">>, #{<<"_id">> => BookId})),
    Now = mfw_clock:now(),
    Id = mfw_session:random_id(),
    Case = #{<<"_id">> => Id, <<"reportId">> => ReportId, <<"bookId">> => BookId,
        <<"bookSlug">> => Slug, <<"title">> => Title, <<"accusedId">> => Accused,
        <<"allegation">> => Details, <<"note">> => Note, <<"status">> => <<"awaiting_response">>,
        <<"openedAt">> => Now, <<"responseDueAt">> => Now + ?RESPONSE_SECONDS},
    ok = mfw_db:insert(?COLLECTION, Case),
    mfw_audit:record(Actor, <<"case.opened">>, #{<<"caseId">> => Id, <<"reportId">> => ReportId}).

-spec mine(map()) -> map().
mine(#{<<"_id">> := UserId}) ->
    Cases = mfw_db:find(?COLLECTION, #{<<"accusedId">> => UserId},
        #{sort => {<<"openedAt">>, -1, <<"_id">>, -1}, limit => 100}),
    #{items => [view(Case) || Case <- Cases]}.

-spec respond(map(), binary(), binary()) -> ok.
respond(User, Id, Text) ->
    Case = own(User, Id),
    Now = mfw_clock:now(),
    #{<<"responseDueAt">> := Due} = Case,
    Due > Now orelse mfw_reply:stop(conflict),
    move(Id, <<"awaiting_response">>, #{<<"$set">> => #{<<"status">> => <<"under_review">>,
        <<"response">> => Text, <<"respondedAt">> => Now}}).

-spec appeal(map(), binary(), binary()) -> ok.
appeal(User, Id, Text) ->
    case own(User, Id) of
        #{<<"outcome">> := <<"upheld">>, <<"appealDueAt">> := Due} ->
            Now = mfw_clock:now(),
            Due > Now orelse mfw_reply:stop(conflict),
            ok = move(Id, <<"decided">>, #{<<"$set">> => #{<<"status">> => <<"appealed">>,
                <<"appeal">> => Text, <<"appealedAt">> => Now},
                <<"$unset">> => #{<<"retainUntil">> => <<>>}}),
            retain_report(Id, undefined);
        _ ->
            mfw_reply:stop(conflict)
    end.

own(#{<<"_id">> := UserId}, Id) ->
    case stored(Id) of
        #{<<"accusedId">> := UserId} = Case -> Case;
        _ -> mfw_reply:stop(not_found)
    end.

stored(Id) ->
    mfw_input:is_id(Id) orelse mfw_reply:stop(not_found),
    mfw_reply:found(mfw_db:find_one(?COLLECTION, #{<<"_id">> => Id})).

move(Id, From, Update) ->
    case mfw_db:modify(?COLLECTION, #{<<"_id">> => Id, <<"status">> => From}, Update) of
        {ok, _} -> ok;
        not_matched -> mfw_reply:stop(conflict)
    end.

-spec queue() -> map().
queue() ->
    Cases = mfw_db:find(?COLLECTION,
        #{<<"status">> => #{<<"$in">> =>
            [<<"awaiting_response">>, <<"under_review">>, <<"appealed">>]}},
        #{sort => {<<"openedAt">>, 1, <<"_id">>, 1}, limit => 100}),
    Users = mfw_users:by_ids([Id || #{<<"accusedId">> := Id} <- Cases]),
    #{items => [staff_view(Case, Users) || Case <- Cases]}.

staff_view(#{<<"accusedId">> := Accused} = Case, Users) ->
    Username =
        case Users of
            #{Accused := #{<<"username">> := Name}} -> Name;
            _ -> Accused
        end,
    Prior = mfw_db:count(?COLLECTION,
        #{<<"accusedId">> => Accused, <<"outcome">> => <<"upheld">>}),
    (view(Case))#{accused => Username, priorUpheld => Prior}.

view(#{<<"_id">> := Id, <<"bookSlug">> := Slug, <<"title">> := Title, <<"status">> := Status,
        <<"responseDueAt">> := ResponseDue} = Case) ->
    Base = #{id => Id, bookSlug => Slug, title => Title, status => Status,
        allegation => maps:get(<<"allegation">>, Case, <<>>),
        responseDueAt => mfw_page:time(ResponseDue)},
    Optional = [{response, <<"response">>}, {outcome, <<"outcome">>},
        {rationale, <<"rationale">>}, {measures, <<"measures">>}, {appeal, <<"appeal">>},
        {appealOutcome, <<"appealOutcome">>}, {appealRationale, <<"appealRationale">>}],
    View = lists:foldl(fun({Key, Field}, Acc) ->
        case Case of
            #{Field := Value} -> Acc#{Key => Value};
            _ -> Acc
        end
    end, Base, Optional),
    case Case of
        #{<<"appealDueAt">> := AppealDue} -> View#{appealDueAt => mfw_page:time(AppealDue)};
        _ -> View
    end.

-spec decide(map(), binary(), map()) -> ok.
decide(#{<<"_id">> := Actor} = Staff, Id, #{<<"outcome">> := Outcome,
        <<"rationale">> := Rationale, <<"measures">> := Requested}) ->
    #{<<"status">> := Status, <<"responseDueAt">> := Due} = Case = stored(Id),
    ok = impartial(Actor, Case),
    Now = mfw_clock:now(),
    Status =:= <<"under_review">> orelse (Status =:= <<"awaiting_response">> andalso Due =< Now)
        orelse mfw_reply:stop(conflict),
    Measures = lists:usort(Requested),
    Outcome =:= <<"upheld">> orelse Measures =:= [] orelse
        mfw_reply:invalid(measures, <<"Denúncia rejeitada não admite medidas"/utf8>>),
    lists:member(<<"close_account">>, Measures) andalso
        not mfw_auth:has_role(Staff, <<"admin">>) andalso mfw_reply:stop(forbidden),
    Applied = apply_measures(Measures, Staff, Case, Rationale),
    Decision = #{<<"status">> => <<"decided">>, <<"outcome">> => Outcome,
        <<"rationale">> => Rationale, <<"measures">> => Measures, <<"applied">> => Applied,
        <<"decidedBy">> => Actor, <<"decidedAt">> => Now},
    {Set, Retain} =
        case Outcome of
            <<"upheld">> ->
                Appeal = Now + ?APPEAL_SECONDS,
                Until = Appeal + retention(),
                {Decision#{<<"appealDueAt">> => Appeal, <<"retainUntil">> => Until}, Until};
            _ ->
                Until = Now + retention(),
                {Decision#{<<"retainUntil">> => Until}, Until}
        end,
    ok = move(Id, Status, #{<<"$set">> => Set}),
    ok = retain_report(Id, Retain),
    mfw_audit:record(Actor, <<"case.decided">>, #{<<"caseId">> => Id, <<"outcome">> => Outcome,
        <<"measures">> => Measures}).

-spec decide_appeal(map(), binary(), map()) -> ok.
decide_appeal(#{<<"_id">> := Actor} = Staff, Id,
        #{<<"outcome">> := Outcome, <<"rationale">> := Rationale}) ->
    #{<<"status">> := Status, <<"decidedBy">> := Decider} = Case = stored_decided(Id),
    Status =:= <<"appealed">> orelse mfw_reply:stop(conflict),
    ok = impartial(Actor, Case),
    Actor =/= Decider orelse mfw_reply:stop(forbidden),
    Applied = maps:get(<<"applied">>, Case),
    lists:member(<<"close_account">>, Applied) andalso Outcome =:= <<"granted">> andalso
        not mfw_auth:has_role(Staff, <<"admin">>) andalso mfw_reply:stop(forbidden),
    ok = case Outcome of
        <<"granted">> -> revert(Applied, Staff, Case);
        <<"denied">> -> ok
    end,
    Until = mfw_clock:now() + retention(),
    ok = move(Id, <<"appealed">>, #{<<"$set">> => reversal(Outcome,
        #{<<"status">> => <<"closed">>, <<"appealOutcome">> => Outcome,
            <<"appealRationale">> => Rationale, <<"retainUntil">> => Until})}),
    ok = retain_report(Id, Until),
    mfw_audit:record(Actor, <<"case.appeal_decided">>,
        #{<<"caseId">> => Id, <<"outcome">> => Outcome}).

reversal(<<"granted">>, Set) ->
    Set#{<<"outcome">> => <<"rejected">>};
reversal(_, Set) ->
    Set.

stored_decided(Id) ->
    case stored(Id) of
        #{<<"decidedBy">> := _} = Case -> Case;
        _ -> mfw_reply:stop(conflict)
    end.

impartial(Actor, #{<<"accusedId">> := Accused, <<"reportId">> := ReportId}) ->
    Reporter =
        case mfw_db:find_one(<<"reports">>, #{<<"_id">> => ReportId}) of
            #{<<"reporterId">> := Id} -> Id;
            undefined -> undefined
        end,
    Actor =/= Accused andalso Actor =/= Reporter orelse mfw_reply:stop(forbidden),
    ok.

apply_measures(Measures, Staff, #{<<"accusedId">> := Accused, <<"bookSlug">> := Slug}, Reason) ->
    lists:filter(fun(Measure) -> measure(Measure, Staff, Accused, Slug, Reason) end, Measures).

measure(<<"remove_book">>, Staff, _Accused, Slug, Reason) ->
    case mfw_db:find_one(<<"books">>, #{<<"slug">> => Slug}) of
        #{<<"state">> := State} when
            State =:= <<"blocked">>; State =:= <<"purging">>; State =:= <<"purged">>
        ->
            false;
        _ ->
            ok = mfw_admin:block(Staff, Slug, Reason),
            true
    end;
measure(<<"suspend_account">>, Staff, Accused, _Slug, Reason) ->
    case mfw_reply:found(mfw_users:get(Accused)) of
        #{<<"suspendedAt">> := _} ->
            false;
        User ->
            ok = mfw_admin:suspend(Staff, User, Reason),
            true
    end;
measure(<<"close_account">>, Staff, Accused, _Slug, _Reason) ->
    ok = mfw_admin:close(Staff, mfw_reply:found(mfw_users:get(Accused))),
    true.

revert(Applied, Staff, #{<<"accusedId">> := Accused, <<"bookSlug">> := Slug}) ->
    lists:foreach(fun
        (<<"remove_book">>) ->
            case mfw_db:find_one(<<"books">>, #{<<"slug">> => Slug}) of
                #{<<"state">> := <<"blocked">>} -> mfw_admin:unblock(Staff, Slug);
                _ -> ok
            end;
        (<<"suspend_account">>) ->
            case mfw_reply:found(mfw_users:get(Accused)) of
                #{<<"closedAt">> := _} -> ok;
                User -> mfw_admin:reinstate(Staff, User)
            end;
        (<<"close_account">>) ->
            mfw_admin:reopen(Staff, mfw_reply:found(mfw_users:get(Accused)))
    end, lists:reverse(lists:sort(Applied))).

retention() ->
    #{evidence_retention_days := Days} = persistent_term:get(mfw_config),
    Days * ?DAY.

retain_report(CaseId, Until) ->
    #{<<"reportId">> := ReportId} = stored(CaseId),
    Update =
        case Until of
            undefined -> #{<<"$unset">> => #{<<"retainUntil">> => <<>>}};
            _ -> #{<<"$set">> => #{<<"retainUntil">> => Until}}
        end,
    _ = mfw_db:update(<<"reports">>, #{<<"_id">> => ReportId}, Update),
    ok.

-spec purge() -> ok.
purge() ->
    Expired = #{<<"retainUntil">> => #{<<"$lte">> => mfw_clock:now()}},
    lists:foreach(fun purge_report/1, mfw_db:find(<<"reports">>, Expired, #{limit => 100})),
    _ = mfw_db:update_many(?COLLECTION, Expired, #{<<"$unset">> => #{<<"allegation">> => <<>>,
        <<"response">> => <<>>, <<"appeal">> => <<>>, <<"retainUntil">> => <<>>}}),
    ok.

purge_report(#{<<"_id">> := Id, <<"attachments">> := Keys}) ->
    lists:foreach(fun mfw_s3:delete/1, Keys),
    _ = mfw_db:update(<<"reports">>, #{<<"_id">> => Id}, #{
        <<"$set">> => #{<<"attachments">> => [], <<"details">> => <<>>, <<"evidence">> => #{}},
        <<"$unset">> => #{<<"retainUntil">> => <<>>}
    }),
    ok.
