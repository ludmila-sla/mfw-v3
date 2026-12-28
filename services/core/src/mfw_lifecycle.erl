-module(mfw_lifecycle).

-export([archive/2, unarchive/2, schedule_deletion/2, cancel_deletion/2, purge/0]).
-export([block/3, unblock/2]).

-define(RETENTION, 30 * 86400).

-spec archive(map(), binary()) -> map().
archive(#{<<"_id">> := Id, <<"state">> := State}, Actor) when
    State =:= <<"draft">>; State =:= <<"published">>
->
    transition(#{<<"_id">> => Id, <<"state">> => State}, Actor, <<"book.archived">>,
        #{<<"$set">> => #{<<"state">> => <<"archived">>, <<"previousState">> => State}});
archive(_, _) ->
    mfw_reply:stop(conflict).

-spec unarchive(map(), binary()) -> map().
unarchive(#{<<"_id">> := Id} = Book, Actor) ->
    transition(#{<<"_id">> => Id, <<"state">> => <<"archived">>}, Actor, <<"book.unarchived">>,
        #{<<"$set">> => #{<<"state">> => restored(Book)},
            <<"$unset">> => #{<<"previousState">> => <<>>}}).

-spec schedule_deletion(map(), binary()) -> map().
schedule_deletion(#{<<"_id">> := Id, <<"state">> := State} = Book, Actor) when
    State =:= <<"draft">>; State =:= <<"published">>; State =:= <<"archived">>
->
    Previous =
        case State of
            <<"archived">> -> maps:get(<<"previousState">>, Book, <<"draft">>);
            _ -> State
        end,
    transition(#{<<"_id">> => Id, <<"state">> => State}, Actor, <<"book.deletion_scheduled">>,
        #{<<"$set">> => #{<<"state">> => <<"deleted">>, <<"previousState">> => Previous,
            <<"deleteAt">> => mfw_clock:now() + ?RETENTION}});
schedule_deletion(_, _) ->
    mfw_reply:stop(conflict).

-spec cancel_deletion(map(), binary()) -> map().
cancel_deletion(#{<<"_id">> := Id} = Book, Actor) ->
    Filter = #{<<"_id">> => Id, <<"state">> => <<"deleted">>,
        <<"deleteAt">> => #{<<"$gt">> => mfw_clock:now()}},
    transition(Filter, Actor, <<"book.deletion_canceled">>,
        #{<<"$set">> => #{<<"state">> => restored(Book)},
            <<"$unset">> => #{<<"previousState">> => <<>>, <<"deleteAt">> => <<>>}}).

-spec block(map(), binary(), binary()) -> map().
block(#{<<"_id">> := Id, <<"state">> := State} = Book, Actor, Reason) when State =/= <<"blocked">> ->
    From =
        case State of
            <<"deleted">> -> maps:get(<<"previousState">>, Book, <<"draft">>);
            _ -> State
        end,
    transition(#{<<"_id">> => Id, <<"state">> => State}, Actor, <<"book.blocked">>,
        #{<<"$set">> => #{<<"state">> => <<"blocked">>, <<"blockedFrom">> => From,
            <<"blockReason">> => Reason},
            <<"$unset">> => #{<<"deleteAt">> => <<>>}});
block(_, _, _) ->
    mfw_reply:stop(conflict).

-spec unblock(map(), binary()) -> map().
unblock(#{<<"_id">> := Id, <<"blockedFrom">> := From} = Book, Actor) ->
    State =
        case From of
            <<"archived">> -> From;
            _ -> restored(Book#{<<"previousState">> => From})
        end,
    transition(#{<<"_id">> => Id, <<"state">> => <<"blocked">>}, Actor, <<"book.unblocked">>,
        #{<<"$set">> => #{<<"state">> => State},
            <<"$unset">> => #{<<"blockedFrom">> => <<>>, <<"blockReason">> => <<>>}});
unblock(_, _) ->
    mfw_reply:stop(conflict).

-spec purge() -> ok.
purge() ->
    _ = mfw_db:update_many(<<"books">>,
        #{<<"state">> => <<"deleted">>, <<"deleteAt">> => #{<<"$lte">> => mfw_clock:now()}},
        #{<<"$set">> => #{<<"state">> => <<"purging">>}}),
    lists:foreach(fun erase_content/1,
        mfw_db:find(<<"books">>, #{<<"state">> => <<"purging">>}, #{limit => 100})).

erase_content(#{<<"_id">> := Id, <<"slug">> := Slug} = Book) ->
    _ = mfw_db:delete(<<"chapters">>, #{<<"bookId">> => Id}),
    ok = case Book of
        #{<<"cover">> := Key} -> mfw_s3:delete(Key);
        _ -> ok
    end,
    ok = mfw_library:forget(Id),
    ok = mfw_comments:forget(Id),
    ok = mfw_notifications:forget(Id),
    ok = mfw_feed:forget(Id),
    ok = mfw_ratings:forget(Id),
    ok = mfw_audit:record(<<"system">>, <<"book.purged">>, #{<<"bookId">> => Id, <<"slug">> => Slug}),
    _ = mfw_db:update(<<"books">>, #{<<"_id">> => Id}, #{
        <<"$set">> => #{<<"state">> => <<"purged">>, <<"chapterOrder">> => []},
        <<"$unset">> => #{<<"title">> => <<>>, <<"synopsis">> => <<>>, <<"tags">> => <<>>,
            <<"warnings">> => <<>>, <<"cover">> => <<>>, <<"search">> => <<>>, <<"previousState">> => <<>>}
    }),
    ok.

restored(#{<<"previousState">> := <<"published">>} = Book) ->
    Published = lists:any(fun(Chapter) -> is_map_key(<<"published">>, Chapter) end,
        mfw_books:chapters(Book)),
    case Published of
        true -> <<"published">>;
        false -> <<"draft">>
    end;
restored(_) ->
    <<"draft">>.

transition(#{<<"_id">> := Id} = Filter, Actor, Action, Update) ->
    case mfw_db:modify(<<"books">>, Filter, Update) of
        {ok, Book} ->
            ok = mfw_audit:record(Actor, Action, #{<<"bookId">> => Id}),
            Book;
        not_matched ->
            mfw_reply:stop(conflict)
    end.
