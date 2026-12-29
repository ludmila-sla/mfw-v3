-module(mfw_ratings).

-export([get/2, set/3, remove/2, forget/1, forget_user/1]).

-define(COLLECTION, <<"ratings">>).

-spec get(mfw_auth:session(), binary()) -> map().
get(#{user := #{<<"_id">> := UserId}} = Session, Slug) ->
    #{<<"_id">> := BookId} = mfw_books:visible(Slug, Session),
    Stars = case mfw_db:find_one(?COLLECTION, #{<<"_id">> => key(UserId, BookId)}) of
        #{<<"stars">> := Value} -> Value;
        undefined -> null
    end,
    #{stars => Stars}.

-spec set(mfw_auth:session(), binary(), 1..5) -> ok.
set(#{user := #{<<"_id">> := UserId}} = Session, Slug, Stars) ->
    #{<<"_id">> := BookId, <<"authorId">> := Author} = mfw_books:visible(Slug, Session),
    (Author =:= UserId orelse mfw_social:blocked_between(UserId, Author))
        andalso mfw_reply:stop(forbidden),
    Update = #{<<"$set">> => #{<<"stars">> => Stars, <<"bookId">> => BookId, <<"userId">> => UserId}},
    case mfw_db:swap(?COLLECTION, #{<<"_id">> => key(UserId, BookId)}, Update) of
        #{<<"stars">> := Old} -> total(BookId, Stars - Old, 0);
        undefined -> total(BookId, Stars, 1)
    end.

-spec remove(mfw_auth:session(), binary()) -> ok.
remove(#{user := #{<<"_id">> := UserId}} = Session, Slug) ->
    #{<<"_id">> := BookId} = mfw_books:visible(Slug, Session),
    case mfw_db:take(?COLLECTION, #{<<"_id">> => key(UserId, BookId)}) of
        #{<<"stars">> := Old} -> total(BookId, -Old, -1);
        undefined -> ok
    end.

-spec forget(binary()) -> ok.
forget(BookId) ->
    _ = mfw_db:delete(?COLLECTION, #{<<"bookId">> => BookId}),
    ok.

-spec forget_user(binary()) -> ok.
forget_user(UserId) ->
    case mfw_db:take(?COLLECTION, #{<<"userId">> => UserId}) of
        #{<<"stars">> := Old, <<"bookId">> := BookId} ->
            ok = total(BookId, -Old, -1),
            forget_user(UserId);
        undefined ->
            ok
    end.

total(BookId, Sum, Count) ->
    _ = mfw_db:update(<<"books">>, #{<<"_id">> => BookId},
        #{<<"$inc">> => #{<<"ratingSum">> => Sum, <<"ratingCount">> => Count}}),
    ok.

key(UserId, BookId) ->
    <<UserId/binary, ":", BookId/binary>>.
