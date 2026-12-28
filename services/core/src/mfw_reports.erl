-module(mfw_reports).

-export([create/2]).

-define(COLLECTION, <<"reports">>).
-define(ANALYSIS_SECONDS, 432000).
-define(PER_HOUR, 10).

-spec create(mfw_auth:session(), map()) -> map().
create(#{user := #{<<"_id">> := UserId}} = Session,
        #{<<"targetType">> := Type, <<"targetId">> := Target, <<"reason">> := Reason} = Input) ->
    {TargetId, Owner, Evidence} = target(Type, Target, Session),
    Owner =/= UserId orelse mfw_reply:stop(forbidden),
    Id = <<UserId/binary, ":", Type/binary, ":", TargetId/binary>>,
    mfw_db:count(?COLLECTION, #{<<"_id">> => Id}) =:= 0 orelse mfw_reply:stop(conflict),
    mfw_rate:allow([{[<<"report:">>, UserId], ?PER_HOUR, 3600}])
        orelse mfw_reply:stop(rate_limited),
    Keys = claim(UserId, maps:get(<<"attachments">>, Input, []), []),
    Now = mfw_clock:now(),
    Due = Now + ?ANALYSIS_SECONDS,
    Doc = #{<<"_id">> => Id, <<"reporterId">> => UserId, <<"targetType">> => Type,
        <<"targetId">> => TargetId, <<"targetOwnerId">> => Owner, <<"reason">> => Reason,
        <<"details">> => maps:get(<<"details">>, Input, <<>>), <<"evidence">> => Evidence,
        <<"attachments">> => Keys, <<"status">> => <<"open">>, <<"createdAt">> => Now,
        <<"dueAt">> => Due},
    case mfw_db:insert(?COLLECTION, Doc) of
        ok ->
            #{id => Id, status => <<"open">>, dueAt => mfw_page:time(Due)};
        duplicate ->
            ok = discard(Keys),
            mfw_reply:stop(conflict)
    end.

target(<<"comment">>, Id, Session) ->
    mfw_input:is_id(Id) orelse mfw_reply:stop(not_found),
    #{<<"userId">> := Owner, <<"bookId">> := BookId, <<"chapterId">> := ChapterId,
        <<"text">> := Text} = mfw_reply:found(mfw_db:find_one(<<"comments">>, #{<<"_id">> => Id})),
    mfw_reply:found(mfw_db:find_one(<<"books">>,
        (mfw_books:listing(Session))#{<<"_id">> => BookId})),
    {Id, Owner, #{<<"text">> => Text, <<"bookId">> => BookId, <<"chapterId">> => ChapterId}};
target(<<"book">>, Slug, Session) ->
    #{<<"_id">> := Id, <<"authorId">> := Owner, <<"title">> := Title} = Book =
        mfw_books:visible(Slug, Session),
    {Id, Owner, #{<<"title">> => Title, <<"synopsis">> => maps:get(<<"synopsis">>, Book, <<>>)}};
target(<<"profile">>, Username, _Session) ->
    #{<<"_id">> := Id, <<"name">> := Name} = User =
        mfw_reply:found(mfw_users:by_username(Username)),
    {Id, Id, #{<<"username">> => Username, <<"name">> => Name,
        <<"bio">> => maps:get(<<"bio">>, User, <<>>)}}.

claim(_UserId, [], Keys) ->
    lists:reverse(Keys);
claim(UserId, [Upload | Rest], Keys) ->
    try mfw_uploads:claim(UserId, <<"evidence">>, Upload) of
        Key -> claim(UserId, Rest, [Key | Keys])
    catch
        throw:{reply, Reply} ->
            ok = discard(Keys),
            throw({reply, Reply})
    end.

discard(Keys) ->
    lists:foreach(fun mfw_s3:delete/1, Keys).
