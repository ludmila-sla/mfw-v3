-module(mfw_privacy).

-export([export/1, request_deletion/1, cancel_deletion/1, purge/0]).

-define(GRACE, 30 * 86400).
-define(EXPORTS_PER_HOUR, 5).
-define(BATCH, 100).
-define(PAGE, 1000).

-define(OWNED, [
    {progress, <<"progress">>, <<"userId">>},
    {history, <<"history">>, <<"userId">>},
    {favorites, <<"favorites">>, <<"userId">>},
    {bookmarks, <<"bookmarks">>, <<"userId">>},
    {lists, <<"lists">>, <<"userId">>},
    {comments, <<"comments">>, <<"userId">>},
    {commentLikes, <<"commentLikes">>, <<"userId">>},
    {ratings, <<"ratings">>, <<"userId">>},
    {following, <<"follows">>, <<"followerId">>},
    {blocks, <<"blocks">>, <<"blockerId">>},
    {notifications, <<"notifications">>, <<"userId">>},
    {readingTime, <<"reading_time">>, <<"userId">>},
    {readingDays, <<"reading_days">>, <<"userId">>},
    {readingSession, <<"reading_sessions">>, <<"_id">>},
    {offlineDevices, <<"offline_devices">>, <<"_id">>},
    {offlineEvents, <<"offline_events">>, <<"userId">>},
    {reports, <<"reports">>, <<"reporterId">>}
]).

-spec export(mfw_auth:session()) -> map().
export(#{user := #{<<"_id">> := UserId} = User}) ->
    mfw_rate:allow([{[<<"export:">>, UserId], ?EXPORTS_PER_HOUR, 3600}])
        orelse mfw_reply:stop(rate_limited),
    Books = all(<<"books">>, #{<<"authorId">> => UserId}),
    BookIds = [Id || #{<<"_id">> := Id} <- Books],
    Collections = maps:from_list(
        [{Name, all(Collection, #{Field => UserId})}
         || {Name, Collection, Field} <- ?OWNED]),
    Collections#{
        generatedAt => mfw_page:time(mfw_clock:now()),
        account => maps:without([<<"search">>, <<"googleSub">>], User),
        books => Books,
        chapters => all(<<"chapters">>, #{<<"bookId">> => #{<<"$in">> => BookIds}})
    }.

all(Collection, Filter) ->
    all(Collection, Filter, 0).

all(Collection, Filter, Skip) ->
    Page = mfw_db:find(Collection, Filter,
        #{sort => {<<"_id">>, 1}, skip => Skip, limit => ?PAGE}),
    case length(Page) of
        ?PAGE -> Page ++ all(Collection, Filter, Skip + ?PAGE);
        _ -> Page
    end.

-spec request_deletion(mfw_auth:session()) -> map().
request_deletion(#{user := #{<<"_id">> := UserId, <<"deleteAt">> := DeleteAt}}) ->
    ok = schedule_books(UserId),
    scheduled(DeleteAt);
request_deletion(#{user := #{<<"_id">> := UserId}}) ->
    DeleteAt = mfw_clock:now() + ?GRACE,
    Statement = #{<<"q">> => #{<<"_id">> => UserId, <<"deleteAt">> => #{<<"$exists">> => false}},
        <<"u">> => #{<<"$set">> => #{<<"deleteAt">> => DeleteAt}}},
    ok = mfw_outbox:transaction(fun(Run) ->
        case Run({<<"update">>, <<"users">>, <<"updates">>, [Statement]}) of
            #{<<"n">> := 1} ->
                mfw_outbox:event(Run, <<"account.deletion_requested">>, #{<<"userId">> => UserId});
            _ ->
                ok
        end
    end),
    ok = schedule_books(UserId),
    ok = mfw_audit:record(UserId, <<"account.deletion_requested">>, #{}),
    scheduled(DeleteAt).

schedule_books(UserId) ->
    Books = all(<<"books">>, #{<<"authorId">> => UserId,
        <<"state">> => #{<<"$in">> => [<<"draft">>, <<"published">>, <<"archived">>]}}),
    lists:foreach(fun(Book) -> mfw_lifecycle:schedule_deletion(Book, UserId) end, Books).

-spec cancel_deletion(mfw_auth:session()) -> ok.
cancel_deletion(#{user := #{<<"_id">> := UserId, <<"deleteAt">> := DeleteAt}}) ->
    DeleteAt > mfw_clock:now() orelse mfw_reply:stop(conflict),
    Books = mfw_db:find(<<"books">>, #{<<"authorId">> => UserId, <<"state">> => <<"deleted">>,
        <<"deleteAt">> => #{<<"$gte">> => DeleteAt}}, #{}),
    lists:foreach(fun(Book) -> mfw_lifecycle:restore_deletion(Book, UserId) end, Books),
    {ok, _} = mfw_users:unset(UserId, <<"deleteAt">>),
    mfw_audit:record(UserId, <<"account.deletion_canceled">>, #{});
cancel_deletion(_) ->
    mfw_reply:stop(conflict).

-spec purge() -> ok.
purge() ->
    Due = #{<<"deleteAt">> => #{<<"$lte">> => mfw_clock:now()},
        <<"status">> => #{<<"$ne">> => <<"deleted">>}},
    mfw_jobs:each(fun erase_account/1, mfw_db:find(<<"users">>, Due, #{limit => ?BATCH})).

erase_account(#{<<"_id">> := UserId} = User) ->
    ok = case User of
        #{<<"suspendedAt">> := _} -> mfw_bans:add(User);
        _ -> ok
    end,
    _ = mfw_db:update_many(<<"books">>,
        #{<<"authorId">> => UserId,
            <<"state">> => #{<<"$in">> => [<<"draft">>, <<"published">>, <<"archived">>,
                <<"deleted">>, <<"blocked">>]}},
        #{<<"$set">> => #{<<"state">> => <<"purging">>}}),
    ok = mfw_comments:forget_user(UserId),
    ok = mfw_ratings:forget_user(UserId),
    ok = mfw_uploads:forget_user(UserId),
    ok = case User of
        #{<<"avatar">> := Key} -> mfw_s3:delete(Key);
        _ -> ok
    end,
    lists:foreach(fun({Collection, Field}) ->
        _ = mfw_db:delete(Collection, #{Field => UserId})
    end, erasable()),
    _ = mfw_db:update(<<"users">>, #{<<"_id">> => UserId}, #{
        <<"$set">> => #{<<"status">> => <<"deleted">>, <<"roles">> => [],
            <<"name">> => <<"Conta excluída"/utf8>>,
            <<"username">> => <<"removido-", UserId/binary>>},
        <<"$unset">> => maps:from_keys([<<"googleSub">>, <<"email">>, <<"phone">>,
            <<"birthDate">>, <<"bio">>, <<"avatar">>, <<"search">>, <<"adultOptIn">>,
            <<"notify">>, <<"premiumUntil">>, <<"premiumVersion">>, <<"deleteAt">>], <<>>)
    }),
    mfw_audit:record(<<"system">>, <<"account.purged">>, #{<<"userId">> => UserId}).

erasable() ->
    [{<<"progress">>, <<"userId">>}, {<<"history">>, <<"userId">>},
        {<<"favorites">>, <<"userId">>}, {<<"bookmarks">>, <<"userId">>},
        {<<"lists">>, <<"userId">>}, {<<"follows">>, <<"followerId">>},
        {<<"follows">>, <<"followeeId">>}, {<<"blocks">>, <<"blockerId">>},
        {<<"blocks">>, <<"blockedId">>}, {<<"notifications">>, <<"userId">>},
        {<<"notifications">>, <<"actorId">>}, {<<"activities">>, <<"authorId">>},
        {<<"reading_sessions">>, <<"_id">>}, {<<"offline_devices">>, <<"_id">>},
        {<<"offline_events">>, <<"userId">>}].

scheduled(DeleteAt) ->
    #{deleteAt => mfw_page:time(DeleteAt)}.
