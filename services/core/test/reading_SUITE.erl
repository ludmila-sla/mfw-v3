-module(reading_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1, end_per_testcase/2]).
-export([heartbeats/1, inactivity/1, sessions/1, limits/1, statistics/1]).

-define(START, 1800000000000).

all() ->
    [statistics, heartbeats, inactivity, sessions, limits].

init_per_suite(Config) ->
    ok = mfw_test:start(),
    Author = mfw_test:user(<<"autora">>),
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, <<"/me/books">>, #{
        title => <<"Obra lida">>, synopsis => <<"Sinopse">>, category => <<"Fantasia">>,
        tags => [], age => <<"12+">>, warnings => []}),
    {201, #{<<"id">> := Chapter}} = mfw_test:post(Author,
        <<"/me/books/", Slug/binary, "/chapters">>, #{title => <<"Um">>}),
    Path = <<"/me/books/", Slug/binary, "/chapters/", Chapter/binary>>,
    {200, _} = mfw_test:put(Author, Path, #{title => <<"Um">>,
        blocks => [#{id => <<"p1">>, text => <<"Texto">>}], version => 0}),
    {200, _} = mfw_test:put(Author, <<Path/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<"/me/books/", Slug/binary, "/publish">>, #{}),
    [{author, Author}, {slug, Slug}, {chapter, Chapter} | Config].

end_per_suite(_Config) ->
    ok = mfw_test:stop().

end_per_testcase(_Case, _Config) ->
    ok = application:unset_env(mfw_core, clock).

heartbeats(Config) ->
    Reader = mfw_test:user(<<"leitora">>),
    at(0),
    Id = open(Reader, Config),
    at(30),
    ?assertEqual(30, beat(Reader, Id, 1, true, 0)),
    ?assertEqual(0, beat(Reader, Id, 1, true, 0)),
    ?assertEqual(0, beat(Reader, Id, 2, true, 0)),
    at(45),
    ?assertEqual(15, beat(Reader, Id, 3, true, 0)),
    at(90),
    ?assertEqual(30, beat(Reader, Id, 4, true, 0)),
    at(3600),
    ?assertEqual(0, beat(Reader, Id, 5, true, 0)),
    at(10),
    ?assertEqual(0, beat(Reader, Id, 6, true, 0)),
    ?assertEqual(75000, total(Reader)),
    ?assertEqual(3, mfw_db:count(<<"outbox">>, #{<<"type">> => <<"reading.credited">>,
        <<"data.userId">> => maps:get(id, Reader)})).

inactivity(Config) ->
    Reader = mfw_test:user(<<"ausente">>),
    at(0),
    Id = open(Reader, Config),
    at(30),
    ?assertEqual(0, beat(Reader, Id, 1, false, 0)),
    at(60),
    ?assertEqual(0, beat(Reader, Id, 2, true, 120)),
    at(90),
    ?assertEqual(30, beat(Reader, Id, 3, true, 119)),
    Author = proplists:get_value(author, Config),
    at(100),
    Own = open(Author, Config),
    at(130),
    ?assertEqual(0, beat(Author, Own, 1, true, 0)).

sessions(Config) ->
    Reader = mfw_test:user(<<"duas_abas">>),
    at(0),
    First = open(Reader, Config),
    Second = open(Reader, Config),
    at(30),
    ?assertMatch({409, _}, send(Reader, First, 1, true, 0)),
    ?assertEqual(30, beat(Reader, Second, 1, true, 0)),
    Other = mfw_test:user(<<"terceira">>),
    ?assertMatch({409, _}, send(Other, Second, 2, true, 0)),
    ?assertMatch({401, _}, send(anonymous, Second, 2, true, 0)),
    ?assertMatch({400, _}, send(Reader, Second, 0, true, 0)),
    ?assertMatch({404, _}, mfw_test:post(Reader, <<"/me/reading/sessions">>,
        #{slug => proplists:get_value(slug, Config), chapterId => <<"x">>})).

limits(Config) ->
    Reader = mfw_test:user(<<"maratona">>),
    Settings = persistent_term:get(mfw_config),
    persistent_term:put(mfw_config, Settings#{reading_daily_limit_seconds => 40}),
    at(0),
    Id = open(Reader, Config),
    at(30),
    ?assertEqual(30, beat(Reader, Id, 1, true, 0)),
    at(60),
    ?assertEqual(10, beat(Reader, Id, 2, true, 0)),
    at(90),
    ?assertEqual(0, beat(Reader, Id, 3, true, 0)),
    persistent_term:put(mfw_config, Settings).

statistics(Config) ->
    Author = proplists:get_value(author, Config),
    Path = <<"/me/books/", (proplists:get_value(slug, Config))/binary, "/stats">>,
    Chapter = proplists:get_value(chapter, Config),
    ?assertMatch({200, #{<<"readers">> := 0, <<"seconds">> := 0,
        <<"chapters">> := [#{<<"seconds">> := 0}]}}, mfw_test:get(Author, Path)),
    Reader = mfw_test:user(<<"contada">>),
    at(0),
    Id = open(Reader, Config),
    at(30),
    ?assertEqual(30, beat(Reader, Id, 1, true, 0)),
    ?assertEqual(0, beat(Reader, Id, 1, true, 0)),
    {200, Stats} = mfw_test:get(Author, Path),
    ?assertMatch(#{<<"readers">> := 1, <<"seconds">> := 30, <<"chapters">> := [#{
        <<"chapterId">> := Chapter, <<"number">> := 1, <<"readers">> := 1,
        <<"seconds">> := 30}]}, Stats),
    ?assertMatch({403, _}, mfw_test:get(Reader, Path)),
    ?assertMatch({401, _}, mfw_test:get(anonymous, Path)).

at(Seconds) ->
    Now = ?START + Seconds * 1000,
    application:set_env(mfw_core, clock, fun() -> Now div 1000 end).

open(Who, Config) ->
    {201, #{<<"sessionId">> := Id, <<"heartbeatSeconds">> := 30}} = mfw_test:post(Who,
        <<"/me/reading/sessions">>, #{slug => proplists:get_value(slug, Config),
            chapterId => proplists:get_value(chapter, Config)}),
    Id.

send(Who, Id, Seq, Visible, Idle) ->
    mfw_test:post(Who, <<"/me/reading/heartbeats">>,
        #{sessionId => Id, seq => Seq, visible => Visible, idleSeconds => Idle}).

beat(Who, Id, Seq, Visible, Idle) ->
    {200, #{<<"creditedSeconds">> := Seconds}} = send(Who, Id, Seq, Visible, Idle),
    Seconds.

total(#{id := Id}) ->
    lists:sum([Milliseconds || #{<<"milliseconds">> := Milliseconds}
        <- mfw_db:find(<<"reading_time">>, #{<<"userId">> => Id}, #{})]).
