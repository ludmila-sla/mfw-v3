-module(mfw_admin).

-export([grant/2, grant/3, revoke/3, suspend/3, reinstate/2, users/1, audit/1]).
-export([reports/1, decide/3, block/3, unblock/2, revise_age/4, add_category/2, remove_category/2]).
-export([close/2, reopen/2]).

-define(REPORTS, <<"reports">>).

-spec grant(binary(), binary()) -> ok.
grant(Username, Role) ->
    grant(<<"system">>, Username, Role).

-spec grant(binary(), binary(), binary()) -> ok.
grant(Actor, Username, Role) ->
    #{<<"_id">> := Id} = target(Username, Role),
    1 = mfw_db:update(<<"users">>, #{<<"_id">> => Id},
        #{<<"$addToSet">> => #{<<"roles">> => Role}}),
    mfw_audit:record(Actor, <<"role.granted">>, #{<<"userId">> => Id, <<"role">> => Role}).

-spec revoke(map(), binary(), binary()) -> ok.
revoke(#{<<"_id">> := Actor}, Username, Role) ->
    #{<<"_id">> := Id} = target(Username, Role),
    Id =:= Actor andalso Role =:= <<"admin">> andalso mfw_reply:stop(forbidden),
    1 = mfw_db:update(<<"users">>, #{<<"_id">> => Id}, #{<<"$pull">> => #{<<"roles">> => Role}}),
    mfw_audit:record(Actor, <<"role.revoked">>, #{<<"userId">> => Id, <<"role">> => Role}).

target(Username, Role) ->
    Role =:= <<"moderator">> orelse Role =:= <<"admin">> orelse mfw_reply:stop(not_found),
    mfw_reply:found(mfw_users:by_username(Username)).

-spec suspend(map(), map(), binary()) -> ok.
suspend(#{<<"_id">> := Actor} = Staff, #{<<"_id">> := Id, <<"roles">> := Roles}, Reason) ->
    Id =/= Actor orelse mfw_reply:stop(forbidden),
    Roles -- [<<"reader">>, <<"author">>] =:= [] orelse mfw_auth:has_role(Staff, <<"admin">>)
        orelse mfw_reply:stop(forbidden),
    {ok, _} = mfw_users:set(Id, #{<<"suspendedAt">> => mfw_clock:now()}),
    mfw_audit:record(Actor, <<"user.suspended">>, #{<<"userId">> => Id, <<"reason">> => Reason}).

-spec reinstate(map(), map()) -> ok.
reinstate(#{<<"_id">> := Actor}, #{<<"_id">> := Id} = User) ->
    Id =/= Actor orelse mfw_reply:stop(forbidden),
    is_map_key(<<"closedAt">>, User) andalso mfw_reply:stop(conflict),
    {ok, _} = mfw_users:unset(Id, <<"suspendedAt">>),
    ok = case User of
        #{<<"status">> := <<"deleted">>} -> mfw_bans:remove(User);
        _ -> ok
    end,
    mfw_audit:record(Actor, <<"user.reinstated">>, #{<<"userId">> => Id}).

-spec close(map(), map()) -> ok.
close(#{<<"_id">> := Actor}, #{<<"_id">> := Id} = User) ->
    Id =/= Actor orelse mfw_reply:stop(forbidden),
    Now = mfw_clock:now(),
    {ok, _} = mfw_users:set(Id, #{<<"closedAt">> => Now, <<"suspendedAt">> => Now}),
    ok = mfw_bans:add(User),
    mfw_audit:record(Actor, <<"account.closed">>, #{<<"userId">> => Id}).

-spec reopen(map(), map()) -> ok.
reopen(#{<<"_id">> := Actor}, #{<<"_id">> := Id} = User) ->
    {ok, _} = mfw_users:unset(Id, <<"closedAt">>),
    {ok, _} = mfw_users:unset(Id, <<"suspendedAt">>),
    ok = mfw_bans:remove(User),
    mfw_audit:record(Actor, <<"account.reopened">>, #{<<"userId">> => Id}).

-spec users(cowboy_req:req()) -> map().
users(Request) ->
    Filter =
        case mfw_input:query(Request, <<"q">>, 30) of
            undefined ->
                #{<<"username">> => #{<<"$exists">> => true}};
            Prefix ->
                #{<<"username">> => #{<<"$gte">> => Prefix,
                    <<"$lt">> => <<Prefix/binary, 16#10FFFF/utf8>>}}
        end,
    {Users, Next} = mfw_page:run(<<"users">>, Filter, <<"createdAt">>, Request),
    #{items => [user_view(User) || User <- Users], nextCursor => Next}.

user_view(#{<<"username">> := Username, <<"roles">> := Roles, <<"status">> := Status,
        <<"createdAt">> := Created} = User) ->
    #{username => Username, name => maps:get(<<"name">>, User, Username), roles => Roles,
        status => Status, suspended => is_map_key(<<"suspendedAt">>, User),
        createdAt => mfw_page:time(Created)}.

-spec audit(cowboy_req:req()) -> map().
audit(Request) ->
    {Entries, Next} = mfw_page:run(<<"audit">>, #{}, <<"at">>, Request),
    Actors = mfw_users:by_ids([Actor || #{<<"actor">> := Actor} <- Entries]),
    #{items => [entry(Entry, Actors) || Entry <- Entries], nextCursor => Next}.

entry(#{<<"_id">> := Id, <<"actor">> := Actor, <<"action">> := Action, <<"data">> := Data,
        <<"at">> := At}, Actors) ->
    #{id => Id, actor => username(Actor, Actors), action => Action, data => Data,
        at => mfw_page:time(At)}.

username(Id, Users) ->
    case Users of
        #{Id := #{<<"username">> := Username}} -> Username;
        _ -> Id
    end.

-spec reports(cowboy_req:req()) -> map().
reports(Request) ->
    Status =
        case mfw_input:query(Request, <<"status">>, 20) of
            undefined -> <<"open">>;
            Value when Value =:= <<"open">>; Value =:= <<"dismissed">>; Value =:= <<"upheld">>;
                    Value =:= <<"escalated">> ->
                Value;
            _ -> mfw_reply:stop(validation_failed)
        end,
    Reports = mfw_db:find(?REPORTS, #{<<"status">> => Status},
        #{sort => {<<"dueAt">>, 1, <<"_id">>, 1}, limit => 100}),
    Users = mfw_users:by_ids(lists:append([[Reporter, Owner]
        || #{<<"reporterId">> := Reporter, <<"targetOwnerId">> := Owner} <- Reports])),
    #{items => [report_view(Report, Users) || Report <- Reports]}.

report_view(#{<<"_id">> := Id, <<"targetType">> := Type, <<"targetId">> := TargetId,
        <<"reporterId">> := Reporter, <<"targetOwnerId">> := Owner, <<"reason">> := Reason,
        <<"details">> := Details, <<"evidence">> := Evidence, <<"attachments">> := Keys,
        <<"status">> := Status, <<"createdAt">> := Created, <<"dueAt">> := Due}, Users) ->
    #{id => Id, targetType => Type, reporter => username(Reporter, Users),
        owner => username(Owner, Users), reason => Reason, details => Details,
        evidence => maps:with([<<"text">>, <<"title">>, <<"synopsis">>, <<"username">>,
            <<"name">>, <<"bio">>], Evidence),
        bookSlug => book_slug(Type, TargetId, Evidence),
        attachments => [mfw_s3:view_url(Key) || Key <- Keys], status => Status,
        createdAt => mfw_page:time(Created), dueAt => mfw_page:time(Due)}.

book_slug(<<"book">>, Id, _Evidence) ->
    slug_of(Id);
book_slug(<<"comment">>, _Id, #{<<"bookId">> := BookId}) ->
    slug_of(BookId);
book_slug(_, _, _) ->
    null.

slug_of(Id) ->
    case mfw_db:find_one(<<"books">>, #{<<"_id">> => Id}) of
        #{<<"slug">> := Slug} -> Slug;
        undefined -> null
    end.

-spec decide(map(), binary(), map()) -> ok.
decide(#{<<"_id">> := Actor} = Staff, Id, #{<<"decision">> := Decision, <<"note">> := Note}) ->
    #{<<"status">> := Status, <<"reporterId">> := Reporter, <<"targetOwnerId">> := Owner} =
        Report = mfw_reply:found(mfw_db:find_one(?REPORTS, #{<<"_id">> => Id})),
    Status =:= <<"open">> orelse mfw_reply:stop(conflict),
    Actor =/= Reporter andalso Actor =/= Owner orelse mfw_reply:stop(forbidden),
    Outcome = apply_decision(Decision, Staff, Report, Note),
    Resolution = retained(Outcome, #{<<"status">> => Outcome, <<"decision">> => Decision,
        <<"note">> => Note, <<"resolvedBy">> => Actor, <<"resolvedAt">> => mfw_clock:now()}),
    case mfw_db:modify(?REPORTS, #{<<"_id">> => Id, <<"status">> => <<"open">>},
            #{<<"$set">> => Resolution}) of
        {ok, _} ->
            mfw_audit:record(Actor, <<"report.resolved">>,
                #{<<"reportId">> => Id, <<"decision">> => Decision, <<"note">> => Note});
        not_matched ->
            mfw_reply:stop(conflict)
    end.

apply_decision(<<"dismiss">>, _Staff, _Report, _Note) ->
    <<"dismissed">>;
apply_decision(<<"open_case">>, #{<<"_id">> := Actor},
        #{<<"targetType">> := <<"book">>, <<"reason">> := <<"plagiarism">>} = Report, Note) ->
    ok = mfw_cases:open(Actor, Report, Note),
    <<"escalated">>;
apply_decision(_, _, #{<<"targetType">> := <<"book">>, <<"reason">> := <<"plagiarism">>}, _) ->
    mfw_reply:invalid(decision, <<"Plágio exige abrir processo com direito de resposta"/utf8>>);
apply_decision(<<"suspend_user">>, Staff, #{<<"targetOwnerId">> := Owner}, Note) ->
    ok = suspend(Staff, mfw_reply:found(mfw_users:get(Owner)), Note),
    <<"upheld">>;
apply_decision(<<"remove_content">>, #{<<"_id">> := Actor},
        #{<<"targetType">> := <<"comment">>, <<"targetId">> := Comment}, Note) ->
    ok = mfw_comments:moderate(Comment),
    ok = mfw_audit:record(Actor, <<"comment.removed">>,
        #{<<"commentId">> => Comment, <<"reason">> => Note}),
    <<"upheld">>;
apply_decision(<<"remove_content">>, Staff,
        #{<<"targetType">> := <<"book">>, <<"targetId">> := BookId}, Note) ->
    case mfw_reply:found(mfw_db:find_one(<<"books">>, #{<<"_id">> => BookId})) of
        #{<<"state">> := <<"blocked">>} -> <<"upheld">>;
        #{<<"slug">> := Slug} ->
            ok = block(Staff, Slug, Note),
            <<"upheld">>
    end;
apply_decision(_, _, _, _) ->
    mfw_reply:invalid(decision, <<"Decisão não se aplica a este tipo de denúncia"/utf8>>).

retained(<<"escalated">>, Resolution) ->
    Resolution;
retained(_, Resolution) ->
    #{evidence_retention_days := Days} = persistent_term:get(mfw_config),
    Resolution#{<<"retainUntil">> => mfw_clock:now() + Days * 86400}.

-spec block(map(), binary(), binary()) -> ok.
block(#{<<"_id">> := Actor}, Slug, Reason) ->
    _ = mfw_lifecycle:block(book(Slug), Actor, Reason),
    ok.

-spec unblock(map(), binary()) -> ok.
unblock(#{<<"_id">> := Actor}, Slug) ->
    _ = mfw_lifecycle:unblock(book(Slug), Actor),
    ok.

-spec revise_age(map(), binary(), binary(), binary()) -> ok.
revise_age(#{<<"_id">> := Actor}, Slug, Age, Reason) ->
    #{<<"_id">> := Id, <<"age">> := Previous} = book(Slug),
    1 = mfw_db:update(<<"books">>, #{<<"_id">> => Id}, #{
        <<"$set">> => #{<<"age">> => Age, <<"moderatedAge">> => Age},
        <<"$inc">> => #{<<"version">> => 1}
    }),
    mfw_audit:record(Actor, <<"book.age_revised">>,
        #{<<"bookId">> => Id, <<"from">> => Previous, <<"to">> => Age, <<"reason">> => Reason}).

book(Slug) ->
    mfw_reply:found(mfw_db:find_one(<<"books">>, #{<<"slug">> => Slug,
        <<"state">> => #{<<"$nin">> => [<<"purging">>, <<"purged">>]}})).

-spec add_category(map(), binary()) -> ok.
add_category(#{<<"_id">> := Actor}, Name) ->
    ok = mfw_categories:add(Name),
    mfw_audit:record(Actor, <<"category.created">>, #{<<"name">> => Name}).

-spec remove_category(map(), binary()) -> ok.
remove_category(#{<<"_id">> := Actor}, Name) ->
    ok = mfw_categories:remove(Name),
    mfw_audit:record(Actor, <<"category.removed">>, #{<<"name">> => Name}).
