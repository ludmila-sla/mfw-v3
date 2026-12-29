-module(mfw_reading).

-export([start/3, beat/2, stats/2, offline/6]).

-define(SESSIONS, <<"reading_sessions">>).
-define(TIME, <<"reading_time">>).
-define(DAYS, <<"reading_days">>).
-define(BRAZIL_OFFSET_MS, 3 * 60 * 60 * 1000).

-spec start(mfw_auth:session(), binary(), binary()) -> map().
start(#{user := #{<<"_id">> := UserId}} = Session, Slug, ChapterId) ->
    #{<<"_id">> := BookId, <<"authorId">> := AuthorId} = readable(Session, Slug, ChapterId),
    Id = binary:encode_hex(crypto:strong_rand_bytes(16), lowercase),
    _ = mfw_db:upsert(?SESSIONS, #{<<"_id">> => UserId}, #{<<"$set">> => #{
        <<"sessionId">> => Id, <<"slug">> => Slug, <<"bookId">> => BookId,
        <<"chapterId">> => ChapterId, <<"authorId">> => AuthorId,
        <<"seq">> => 0, <<"lastAt">> => mfw_clock:now_ms()}}),
    #{sessionId => Id, heartbeatSeconds => setting(reading_heartbeat_seconds),
        idleSeconds => setting(reading_idle_seconds)}.

-spec beat(mfw_auth:session(), map()) -> map().
beat(#{user := #{<<"_id">> := UserId}} = Session, #{<<"sessionId">> := Id, <<"seq">> := Seq,
        <<"visible">> := Visible, <<"idleSeconds">> := Idle}) ->
    case mfw_db:find_one(?SESSIONS, #{<<"_id">> => UserId}) of
        #{<<"sessionId">> := Id, <<"seq">> := Last} when Seq =< Last ->
            #{creditedSeconds => 0};
        #{<<"sessionId">> := Id} = Reading ->
            Active = Visible andalso Idle < setting(reading_idle_seconds),
            #{creditedSeconds => record(Session, Reading, Seq, Active) div 1000};
        _ ->
            mfw_reply:stop(conflict)
    end.

-spec offline(mfw_auth:session(), binary(), binary(), integer(), non_neg_integer(),
    fun((mfw_outbox:run()) -> ok)) -> non_neg_integer().
offline(#{user := #{<<"_id">> := UserId}} = Session, Slug, ChapterId, EndedAt, Active, Claim) ->
    #{<<"_id">> := BookId, <<"authorId">> := AuthorId} = readable(Session, Slug, ChapterId),
    Day = day(EndedAt),
    Left = setting(reading_daily_limit_seconds) * 1000 - spent(<<UserId/binary, ":", Day/binary>>),
    Credit = case AuthorId =/= UserId of
        true -> max(0, min(Active, Left));
        false -> 0
    end,
    mfw_outbox:transaction(fun(Run) ->
        ok = Claim(Run),
        Credit > 0 andalso
            (ok = credited(Run, UserId, BookId, AuthorId, ChapterId, Day, Credit)),
        Credit
    end).

-spec stats(mfw_auth:session(), binary()) -> map().
stats(Session, Slug) ->
    #{<<"_id">> := BookId} = Book = mfw_books:owned(Slug, Session),
    PerReader = fun(Key) -> [
        #{<<"$group">> => #{<<"_id">> => Key, <<"ms">> => #{<<"$sum">> => <<"$milliseconds">>}}}
    ] end,
    Count = fun(Key) -> #{<<"$group">> => #{<<"_id">> => Key,
        <<"readers">> => #{<<"$sum">> => 1}, <<"ms">> => #{<<"$sum">> => <<"$ms">>}}} end,
    [#{<<"total">> := Total, <<"chapters">> := Rows}] = mfw_db:aggregate(?TIME, [
        #{<<"$match">> => #{<<"bookId">> => BookId}},
        #{<<"$facet">> => #{
            <<"total">> => PerReader(<<"$userId">>) ++ [Count(null)],
            <<"chapters">> => PerReader(#{<<"chapter">> => <<"$chapterId">>,
                <<"user">> => <<"$userId">>}) ++ [Count(<<"$_id.chapter">>)]
        }}
    ]),
    ByChapter = maps:from_list([{Id, Row} || #{<<"_id">> := Id} = Row <- Rows]),
    Chapters = [maps:merge(#{chapterId => Id, number => Number, title => Title},
            amounts(maps:get(Id, ByChapter, none)))
        || {Number, #{<<"_id">> := Id, <<"title">> := Title}}
            <- lists:enumerate(mfw_books:chapters(Book))],
    All = case Total of
        [Row] -> amounts(Row);
        [] -> amounts(none)
    end,
    All#{chapters => Chapters}.

amounts(#{<<"readers">> := Readers, <<"ms">> := Milliseconds}) ->
    #{readers => Readers, seconds => Milliseconds div 1000};
amounts(none) ->
    #{readers => 0, seconds => 0}.

record(Session, #{<<"_id">> := UserId, <<"sessionId">> := Id, <<"slug">> := Slug,
        <<"chapterId">> := ChapterId, <<"seq">> := Last, <<"lastAt">> := LastAt}, Seq, Active) ->
    #{<<"_id">> := BookId, <<"authorId">> := AuthorId} = readable(Session, Slug, ChapterId),
    Now = mfw_clock:now_ms(),
    Day = day(Now),
    DayId = <<UserId/binary, ":", Day/binary>>,
    Credit = case Active andalso AuthorId =/= UserId of
        true -> credit(Now - LastAt, spent(DayId));
        false -> 0
    end,
    Claim = #{<<"q">> => #{<<"_id">> => UserId, <<"sessionId">> => Id, <<"seq">> => Last,
            <<"lastAt">> => LastAt},
        <<"u">> => #{<<"$set">> => #{<<"seq">> => Seq, <<"lastAt">> => Now}}},
    mfw_outbox:transaction(fun(Run) ->
        case Run({<<"update">>, ?SESSIONS, <<"updates">>, [Claim]}) of
            #{<<"n">> := 1} when Credit > 0 ->
                ok = credited(Run, UserId, BookId, AuthorId, ChapterId, Day, Credit),
                Credit;
            _ ->
                0
        end
    end).

credited(Run, UserId, BookId, AuthorId, ChapterId, Day, Milliseconds) ->
    add(Run, ?DAYS, <<UserId/binary, ":", Day/binary>>,
        #{<<"userId">> => UserId, <<"day">> => Day}, Milliseconds),
    add(Run, ?TIME, <<UserId/binary, ":", ChapterId/binary, ":", Day/binary>>,
        #{<<"userId">> => UserId, <<"bookId">> => BookId, <<"chapterId">> => ChapterId,
            <<"authorId">> => AuthorId, <<"day">> => Day}, Milliseconds),
    mfw_outbox:event(Run, <<"reading.credited">>, #{<<"userId">> => UserId,
        <<"bookId">> => BookId, <<"chapterId">> => ChapterId,
        <<"authorId">> => AuthorId, <<"milliseconds">> => Milliseconds}).

add(Run, Collection, Id, Fields, Milliseconds) ->
    Statement = #{<<"q">> => #{<<"_id">> => Id},
        <<"u">> => #{<<"$setOnInsert">> => Fields,
            <<"$inc">> => #{<<"milliseconds">> => Milliseconds}},
        <<"upsert">> => true},
    #{<<"n">> := 1} = Run({<<"update">>, Collection, <<"updates">>, [Statement]}),
    ok.

credit(Elapsed, Spent) ->
    Beat = setting(reading_heartbeat_seconds) * 1000,
    Left = setting(reading_daily_limit_seconds) * 1000 - Spent,
    case Elapsed > 0 andalso Elapsed =< 2 * Beat of
        true -> max(0, lists:min([Elapsed, Beat, Left]));
        false -> 0
    end.

spent(DayId) ->
    case mfw_db:find_one(?DAYS, #{<<"_id">> => DayId}) of
        #{<<"milliseconds">> := Milliseconds} -> Milliseconds;
        undefined -> 0
    end.

day(Milliseconds) ->
    {{Year, Month, Day}, _} =
        calendar:system_time_to_universal_time(Milliseconds - ?BRAZIL_OFFSET_MS, millisecond),
    iolist_to_binary(io_lib:format("~4..0b-~2..0b-~2..0b", [Year, Month, Day])).

readable(Session, Slug, ChapterId) ->
    Book = mfw_books:visible(Slug, Session),
    case mfw_books:chapter(Book, ChapterId) of
        #{<<"published">> := _} -> Book;
        _ -> mfw_reply:stop(not_found)
    end.

setting(Name) ->
    mfw_settings:get(Name).
