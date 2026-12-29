-module(mfw_offline).

-export([devices/1, authorize/3, remove/2, sync/3]).

-define(DEVICES, <<"offline_devices">>).
-define(EVENTS, <<"offline_events">>).
-define(MAX_EVENT_MS, 4 * 60 * 60 * 1000).
-define(SKEW_MS, 60000).
-define(DAY_MS, 24 * 60 * 60 * 1000).

-spec devices(mfw_auth:session()) -> map().
devices(#{user := #{<<"_id">> := UserId}}) ->
    #{items => [#{id => Id, name => Name} || #{<<"id">> := Id, <<"name">> := Name} <- registered(UserId)]}.

-spec authorize(mfw_auth:session(), binary(), binary()) -> map().
authorize(#{user := #{<<"_id">> := UserId} = User}, DeviceId, Name) ->
    Until = case mfw_premium:until(User) of
        null -> mfw_reply:stop(forbidden);
        Premium -> Premium
    end,
    ok = valid_id(DeviceId),
    Now = mfw_clock:now_ms(),
    _ = mfw_db:upsert(?DEVICES, #{<<"_id">> => UserId},
        #{<<"$setOnInsert">> => #{<<"devices">> => [], <<"version">> => 0}}),
    case lists:any(fun(#{<<"id">> := Id}) -> Id =:= DeviceId end, registered(UserId)) of
        true -> ok;
        false -> add(UserId, #{<<"id">> => DeviceId, <<"name">> => Name, <<"createdAt">> => Now})
    end,
    #{expiresAt => min(Until, Now + window())}.

-spec remove(mfw_auth:session(), binary()) -> ok.
remove(#{user := #{<<"_id">> := UserId}}, DeviceId) ->
    _ = mfw_db:update(?DEVICES, #{<<"_id">> => UserId},
        #{<<"$pull">> => #{<<"devices">> => #{<<"id">> => DeviceId}}}),
    ok.

-spec sync(mfw_auth:session(), binary(), [map()]) -> map().
sync(#{user := #{<<"_id">> := UserId}} = Session, DeviceId, Events) ->
    lists:any(fun(#{<<"id">> := Id}) -> Id =:= DeviceId end, registered(UserId))
        orelse mfw_reply:stop(forbidden),
    #{items => [event(Session, Event) || Event <- Events]}.

add(UserId, Device) ->
    Last = integer_to_binary(limit() - 1),
    Free = #{<<"_id">> => UserId, <<"devices.", Last/binary>> => #{<<"$exists">> => false},
        <<"devices.id">> => #{<<"$ne">> => maps:get(<<"id">>, Device)}},
    case mfw_db:update(?DEVICES, Free, #{<<"$push">> => #{<<"devices">> => Device}}) of
        1 -> ok;
        0 -> mfw_reply:stop(conflict)
    end.

event(#{user := #{<<"_id">> := UserId} = User} = Session, #{<<"eventId">> := EventId} = Event) ->
    Key = <<UserId/binary, ":", EventId/binary>>,
    case mfw_db:find_one(?EVENTS, #{<<"_id">> => Key}) of
        undefined ->
            #{<<"version">> := Version} = mfw_db:find_one(?DEVICES, #{<<"_id">> => UserId}),
            case plausible(User, Event) andalso not overlaps(UserId, Event) of
                true -> credit(Session, Key, Version, Event);
                false -> result(EventId, <<"rejected">>, 0)
            end;
        _ ->
            result(EventId, <<"duplicate">>, 0)
    end.

plausible(User, #{<<"startedAt">> := Start, <<"endedAt">> := End,
        <<"activeSeconds">> := Active}) ->
    Now = mfw_clock:now_ms(),
    Start < End andalso End =< Now + ?SKEW_MS
        andalso Start >= Now - window()
        andalso End - Start =< ?MAX_EVENT_MS
        andalso Active * 1000 =< End - Start
        andalso End =< maps:get(<<"premiumUntil">>, User, 0).

overlaps(UserId, #{<<"startedAt">> := Start, <<"endedAt">> := End}) ->
    mfw_db:find_one(?EVENTS, #{<<"userId">> => UserId,
        <<"startedAt">> => #{<<"$lt">> => End}, <<"endedAt">> => #{<<"$gt">> => Start}}) =/= undefined.

credit(Session, Key, Version, #{<<"eventId">> := EventId, <<"slug">> := Slug,
        <<"chapterId">> := ChapterId, <<"startedAt">> := Start, <<"endedAt">> := End,
        <<"activeSeconds">> := Active}) ->
    #{user := #{<<"_id">> := UserId}} = Session,
    Claim = fun(Run) ->
        Turn = #{<<"q">> => #{<<"_id">> => UserId, <<"version">> => Version},
            <<"u">> => #{<<"$inc">> => #{<<"version">> => 1}}},
        case Run({<<"update">>, ?DEVICES, <<"updates">>, [Turn]}) of
            #{<<"n">> := 1} ->
                Doc = #{<<"_id">> => Key, <<"userId">> => UserId, <<"startedAt">> => Start,
                    <<"endedAt">> => End},
                #{<<"n">> := 1} = Run({<<"insert">>, ?EVENTS, <<"documents">>, [Doc]}),
                ok;
            _ ->
                mfw_reply:stop(conflict)
        end
    end,
    try mfw_reading:offline(Session, Slug, ChapterId, End, Active * 1000, Claim) of
        Milliseconds -> result(EventId, <<"credited">>, Milliseconds div 1000)
    catch
        throw:{reply, {error, Code}} when Code =:= not_found; Code =:= forbidden ->
            result(EventId, <<"rejected">>, 0)
    end.

result(EventId, Status, Seconds) ->
    #{eventId => EventId, status => Status, creditedSeconds => Seconds}.

registered(UserId) ->
    case mfw_db:find_one(?DEVICES, #{<<"_id">> => UserId}) of
        #{<<"devices">> := Devices} -> Devices;
        undefined -> []
    end.

valid_id(Id) ->
    case mfw_input:is_id(Id) of
        true -> ok;
        false -> mfw_reply:stop(validation_failed)
    end.

limit() ->
    maps:get(offline_device_limit, persistent_term:get(mfw_config)).

window() ->
    maps:get(offline_days, persistent_term:get(mfw_config)) * ?DAY_MS.
