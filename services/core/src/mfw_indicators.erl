-module(mfw_indicators).

-export([summary/0]).

-define(PERIOD_DAYS, 30).

-spec summary() -> map().
summary() ->
    Since = mfw_clock:now() - ?PERIOD_DAYS * 24 * 60 * 60,
    {Readers, Milliseconds} = reading(day(Since)),
    #{
        accounts => mfw_db:count(<<"users">>, #{<<"status">> => <<"active">>}),
        suspendedAccounts => mfw_db:count(<<"users">>,
            #{<<"suspendedAt">> => #{<<"$exists">> => true}}),
        publishedBooks => mfw_db:count(<<"books">>, #{<<"state">> => <<"published">>}),
        openReports => mfw_db:count(<<"reports">>, #{<<"status">> => <<"open">>}),
        openCases => mfw_db:count(<<"cases">>, #{<<"status">> => #{<<"$in">> =>
            [<<"awaiting_response">>, <<"under_review">>, <<"appealed">>]}}),
        readers30d => Readers,
        readingSeconds30d => Milliseconds div 1000
    }.

reading(Since) ->
    case mfw_db:aggregate(<<"reading_days">>, [
        #{<<"$match">> => #{<<"day">> => #{<<"$gte">> => Since}}},
        #{<<"$group">> => #{<<"_id">> => <<"$userId">>,
            <<"ms">> => #{<<"$sum">> => <<"$milliseconds">>}}},
        #{<<"$group">> => #{<<"_id">> => null, <<"readers">> => #{<<"$sum">> => 1},
            <<"ms">> => #{<<"$sum">> => <<"$ms">>}}}
    ]) of
        [#{<<"readers">> := Readers, <<"ms">> := Milliseconds}] -> {Readers, Milliseconds};
        [] -> {0, 0}
    end.

day(Seconds) ->
    {{Year, Month, Day}, _} = calendar:system_time_to_universal_time(Seconds, second),
    iolist_to_binary(io_lib:format("~4..0b-~2..0b-~2..0b", [Year, Month, Day])).
