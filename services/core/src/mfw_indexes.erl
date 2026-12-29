-module(mfw_indexes).

-export([all/0]).

-spec all() -> [{binary(), [map()]}].
all() ->
    [
        {<<"users">>, [unique([<<"googleSub">>]), unique([<<"username">>]), unique([<<"phone">>]),
            index([<<"deleteAt">>])]},
        {<<"books">>, [unique([<<"slug">>]), index([<<"authorId">>]),
            index([<<"state">>, <<"publishedAt">>])]},
        {<<"chapters">>, [index([<<"bookId">>])]},
        {<<"progress">>, [index([<<"userId">>, <<"readAt">>]), index([<<"bookId">>])]},
        {<<"history">>, [index([<<"userId">>, <<"readAt">>]), index([<<"bookId">>])]},
        {<<"favorites">>, [index([<<"userId">>, <<"createdAt">>]), index([<<"bookId">>]),
            index([<<"bookId">>, <<"_id">>])]},
        {<<"bookmarks">>, [index([<<"userId">>, <<"bookId">>, <<"createdAt">>]),
            index([<<"bookId">>])]},
        {<<"comments">>, [index([<<"chapterId">>, <<"parentId">>, <<"createdAt">>]),
            index([<<"parentId">>]), index([<<"bookId">>]), index([<<"userId">>])]},
        {<<"commentLikes">>, [index([<<"commentId">>]), index([<<"userId">>])]},
        {<<"notifications">>, [index([<<"userId">>, <<"createdAt">>, <<"_id">>]),
            index([<<"bookId">>]), index([<<"actorId">>])]},
        {<<"activities">>, [index([<<"authorId">>, <<"at">>]), index([<<"bookId">>])]},
        {<<"reports">>, [index([<<"status">>, <<"dueAt">>]), index([<<"targetOwnerId">>]),
            index([<<"retainUntil">>]), index([<<"reporterId">>])]},
        {<<"cases">>, [index([<<"accusedId">>]), index([<<"status">>, <<"openedAt">>]),
            index([<<"retainUntil">>])]},
        {<<"bans">>, [index([<<"userId">>]), index([<<"expiresAt">>])]},
        {<<"offline_events">>, [index([<<"userId">>, <<"startedAt">>])]},
        {<<"reading_time">>, [index([<<"authorId">>, <<"day">>]), index([<<"bookId">>, <<"day">>]),
            index([<<"userId">>])]},
        {<<"reading_days">>, [index([<<"day">>]), index([<<"userId">>])]},
        {<<"uploads">>, [index([<<"owner">>]), index([<<"createdAt">>])]},
        {<<"audit">>, [index([<<"at">>, <<"_id">>])]},
        {<<"ratings">>, [index([<<"bookId">>]), index([<<"userId">>])]},
        {<<"outbox">>, [index([<<"sent">>, <<"occurredAt">>])]},
        {<<"consumed">>, [index([<<"at">>])]},
        {<<"follows">>, [index([<<"followerId">>]), index([<<"followeeId">>]),
            index([<<"followeeId">>, <<"_id">>])]},
        {<<"blocks">>, [index([<<"blockerId">>]), index([<<"blockedId">>])]},
        {<<"lists">>, [index([<<"userId">>, <<"createdAt">>]), index([<<"bookIds">>])]}
    ].

unique(Fields) ->
    (index(Fields))#{<<"unique">> => true, <<"sparse">> => true}.

index(Fields) ->
    Key =
        case Fields of
            [Field] -> #{Field => 1};
            _ -> list_to_tuple(lists:append([[Field, 1] || Field <- Fields]))
        end,
    #{<<"key">> => Key, <<"name">> => iolist_to_binary(lists:join(<<"_">>, Fields))}.
