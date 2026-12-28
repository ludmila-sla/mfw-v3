-module(mfw_social).

-export([follow/2, unfollow/2, block/2, unblock/2, relation/2, blocks/1, suggestions/1,
    counts/1, blocked_between/2]).

-define(MAX_FOLLOWING, 5000).
-define(MAX_BLOCKS, 1000).
-define(SUGGESTIONS, 6).

-spec follow(mfw_auth:session(), binary()) -> ok.
follow(Session, Username) ->
    {UserId, TargetId} = pair(Session, Username),
    blocked_between(UserId, TargetId) andalso mfw_reply:stop(forbidden),
    mfw_db:count(<<"follows">>, #{<<"followerId">> => UserId}) < ?MAX_FOLLOWING
        orelse mfw_reply:stop(conflict),
    Fields = #{<<"followerId">> => UserId, <<"followeeId">> => TargetId,
        <<"createdAt">> => mfw_clock:now_ms()},
    _ = mfw_outbox:once(<<"follows">>, key(UserId, TargetId), Fields, <<"follower.added">>,
        #{<<"followerId">> => UserId, <<"authorId">> => TargetId}),
    ok.

-spec unfollow(mfw_auth:session(), binary()) -> ok.
unfollow(Session, Username) ->
    {UserId, TargetId} = pair(Session, Username),
    remove(<<"follows">>, key(UserId, TargetId)).

-spec block(mfw_auth:session(), binary()) -> ok.
block(Session, Username) ->
    {UserId, TargetId} = pair(Session, Username),
    mfw_db:count(<<"blocks">>, #{<<"blockerId">> => UserId}) < ?MAX_BLOCKS
        orelse mfw_reply:stop(conflict),
    _ = mfw_db:insert(<<"blocks">>, #{<<"_id">> => key(UserId, TargetId),
        <<"blockerId">> => UserId, <<"blockedId">> => TargetId,
        <<"createdAt">> => mfw_clock:now_ms()}),
    ok = remove(<<"follows">>, key(UserId, TargetId)),
    remove(<<"follows">>, key(TargetId, UserId)).

-spec unblock(mfw_auth:session(), binary()) -> ok.
unblock(Session, Username) ->
    {UserId, TargetId} = pair(Session, Username),
    remove(<<"blocks">>, key(UserId, TargetId)).

-spec relation(mfw_auth:session(), binary()) -> map().
relation(Session, Username) ->
    {UserId, TargetId} = pair(Session, Username),
    #{
        following => exists(<<"follows">>, key(UserId, TargetId)),
        blocked => exists(<<"blocks">>, key(UserId, TargetId))
    }.

-spec blocks(mfw_auth:session()) -> [map()].
blocks(#{user := #{<<"_id">> := UserId}}) ->
    Docs = mfw_db:find(<<"blocks">>, #{<<"blockerId">> => UserId},
        #{sort => {<<"createdAt">>, -1}, limit => ?MAX_BLOCKS}),
    cards([Id || #{<<"blockedId">> := Id} <- Docs]).

-spec suggestions(mfw_auth:session()) -> [map()].
suggestions(Session) ->
    Books = mfw_db:find(<<"books">>, mfw_books:listing(Session),
        #{sort => {<<"publishedAt">>, -1}, limit => 200, projection => #{<<"authorId">> => 1}}),
    Skip = hidden(Session),
    Ids = unique([Id || #{<<"authorId">> := Id} <- Books, not lists:member(Id, Skip)]),
    cards(lists:sublist(Ids, ?SUGGESTIONS)).

-spec counts(binary()) -> #{followers := non_neg_integer(), following := non_neg_integer()}.
counts(UserId) ->
    #{
        followers => mfw_db:count(<<"follows">>, #{<<"followeeId">> => UserId}),
        following => mfw_db:count(<<"follows">>, #{<<"followerId">> => UserId})
    }.

-spec blocked_between(binary(), binary()) -> boolean().
blocked_between(First, Second) ->
    exists(<<"blocks">>, key(First, Second)) orelse exists(<<"blocks">>, key(Second, First)).

hidden(#{user := #{<<"_id">> := UserId}}) ->
    Followed = [Id || #{<<"followeeId">> := Id}
        <- mfw_db:find(<<"follows">>, #{<<"followerId">> => UserId}, #{})],
    Blocked = [Id || #{<<"blockedId">> := Id}
        <- mfw_db:find(<<"blocks">>, #{<<"blockerId">> => UserId}, #{})],
    Blockers = [Id || #{<<"blockerId">> := Id}
        <- mfw_db:find(<<"blocks">>, #{<<"blockedId">> => UserId}, #{})],
    [UserId | Followed ++ Blocked ++ Blockers];
hidden(anonymous) ->
    [].

cards(Ids) ->
    Users = mfw_users:by_ids(Ids),
    [mfw_profile_handler:author(map_get(Id, Users)) || Id <- Ids, is_map_key(Id, Users)].

pair(#{user := #{<<"_id">> := UserId}}, Username) ->
    #{<<"_id">> := TargetId} = mfw_reply:found(mfw_users:by_username(Username)),
    TargetId =/= UserId orelse mfw_reply:stop(conflict),
    {UserId, TargetId}.

unique(Values) ->
    lists:reverse(lists:foldl(fun(Value, Seen) ->
        case lists:member(Value, Seen) of
            true -> Seen;
            false -> [Value | Seen]
        end
    end, [], Values)).

exists(Collection, Id) ->
    mfw_db:count(Collection, #{<<"_id">> => Id}) > 0.

remove(Collection, Id) ->
    _ = mfw_db:delete(Collection, #{<<"_id">> => Id}),
    ok.

key(From, To) ->
    <<From/binary, ":", To/binary>>.
