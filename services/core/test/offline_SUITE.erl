-module(offline_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1, end_per_testcase/2]).
-export([devices/1, sync/1, rejected/1]).

-define(NOW, 1800000000000).
-define(HOUR, 3600000).

all() ->
    [devices, sync, rejected].

init_per_suite(Config) ->
    true = os:putenv("MFW_MONGO_DATABASE", "mfw_test_offline"),
    ok = mfw_test:start(),
    Author = mfw_test:user(<<"autoraoff">>),
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, <<"/me/books">>, #{
        title => <<"Obra offline">>, synopsis => <<"Sinopse">>, category => <<"Fantasia">>,
        tags => [], age => <<"12+">>, warnings => []}),
    {201, #{<<"id">> := Chapter}} = mfw_test:post(Author,
        <<"/me/books/", Slug/binary, "/chapters">>, #{title => <<"Um">>}),
    Path = <<"/me/books/", Slug/binary, "/chapters/", Chapter/binary>>,
    {200, _} = mfw_test:put(Author, Path, #{title => <<"Um">>,
        blocks => [#{id => <<"p1">>, text => <<"Texto">>}], version => 0}),
    {200, _} = mfw_test:put(Author, <<Path/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<"/me/books/", Slug/binary, "/publish">>, #{}),
    [{slug, Slug}, {chapter, Chapter} | Config].

end_per_suite(_Config) ->
    ok = mfw_test:stop().

end_per_testcase(_Case, _Config) ->
    ok = application:unset_env(mfw_core, clock).

devices(_Config) ->
    clock(),
    Free = mfw_test:user(<<"semplano">>),
    ?assertMatch({403, _}, authorize(Free, <<"a">>)),
    Reader = premium(<<"assinante">>, ?NOW + 30 * 24 * ?HOUR),
    {200, #{<<"expiresAt">> := Expires}} = authorize(Reader, <<"a">>),
    ?assertEqual(?NOW + 7 * 24 * ?HOUR, Expires),
    {200, _} = authorize(Reader, <<"b">>),
    {200, _} = authorize(Reader, <<"c">>),
    ?assertMatch({409, _}, authorize(Reader, <<"d">>)),
    ?assertMatch({200, _}, authorize(Reader, <<"a">>)),
    ?assertMatch({204, _}, mfw_test:delete(Reader, <<"/me/offline/devices/b">>)),
    ?assertMatch({200, _}, authorize(Reader, <<"d">>)),
    Ending = premium(<<"acabando">>, ?NOW + ?HOUR),
    ?assertMatch({200, #{<<"expiresAt">> := _}}, authorize(Ending, <<"a">>)),
    {200, #{<<"expiresAt">> := Short}} = authorize(Ending, <<"a">>),
    ?assertEqual(?NOW + ?HOUR, Short).

sync(Config) ->
    clock(),
    Reader = premium(<<"viajante">>, ?NOW + 24 * ?HOUR),
    {200, _} = authorize(Reader, <<"cel">>),
    Event = event(Config, <<"evento-0001">>, ?NOW - 2 * ?HOUR, ?NOW - ?HOUR, 600),
    ?assertMatch([#{<<"status">> := <<"credited">>, <<"creditedSeconds">> := 600}],
        send(Reader, [Event])),
    ?assertMatch([#{<<"status">> := <<"duplicate">>, <<"creditedSeconds">> := 0}],
        send(Reader, [Event])),
    ?assertEqual(600000, total(Reader)),
    ?assertMatch({403, _}, post(Reader, <<"outro">>, [Event])).

rejected(Config) ->
    clock(),
    Reader = premium(<<"fraude">>, ?NOW + 24 * ?HOUR),
    {200, _} = authorize(Reader, <<"cel">>),
    Good = event(Config, <<"evento-base">>, ?NOW - 3 * ?HOUR, ?NOW - 2 * ?HOUR, 60),
    [#{<<"status">> := <<"credited">>}] = send(Reader, [Good]),
    Bad = [
        event(Config, <<"sobreposto">>, ?NOW - 150 * 60000, ?NOW - ?HOUR, 60),
        event(Config, <<"no-futuro">>, ?NOW, ?NOW + ?HOUR, 60),
        event(Config, <<"muito-antigo">>, ?NOW - 9 * 24 * ?HOUR, ?NOW - 9 * 24 * ?HOUR + 60000, 60),
        event(Config, <<"tempo-demais">>, ?NOW - 60000, ?NOW, 61),
        (event(Config, <<"sem-capitulo">>, ?NOW - 60000, ?NOW, 30))#{chapterId => <<"x">>}
    ],
    ?assertEqual(lists:duplicate(5, <<"rejected">>),
        [Status || #{<<"status">> := Status} <- send(Reader, Bad)]),
    Expired = premium(<<"vencida">>, ?NOW - 2 * ?HOUR),
    Old = premium(<<"vencida">>, ?NOW + ?HOUR),
    ?assertEqual(maps:get(id, Expired), maps:get(id, Old)),
    {200, _} = authorize(Old, <<"cel">>),
    Ended = premium(<<"vencida">>, ?NOW - 2 * ?HOUR),
    ?assertMatch([#{<<"status">> := <<"rejected">>}],
        send(Ended, [event(Config, <<"apos-o-fim">>, ?NOW - ?HOUR, ?NOW, 60)])),
    ?assertEqual(60000, total(Reader)).

clock() ->
    application:set_env(mfw_core, clock, fun() -> ?NOW div 1000 end).

premium(Name, Until) ->
    #{id := Id} = User = mfw_test:user(Name),
    _ = mfw_db:update(<<"users">>, #{<<"_id">> => Id},
        #{<<"$set">> => #{<<"premiumUntil">> => Until}}),
    User.

authorize(Who, Device) ->
    mfw_test:put(Who, <<"/me/offline/devices/", Device/binary>>, #{name => <<"Celular">>}).

event(Config, Id, Start, End, Seconds) ->
    #{eventId => Id, slug => proplists:get_value(slug, Config),
        chapterId => proplists:get_value(chapter, Config), startedAt => Start, endedAt => End,
        activeSeconds => Seconds}.

post(Who, Device, Events) ->
    mfw_test:post(Who, <<"/me/offline/sync">>, #{deviceId => Device, events => Events}).

send(Who, Events) ->
    {200, #{<<"items">> := Items}} = post(Who, <<"cel">>, Events),
    Items.

total(#{id := Id}) ->
    lists:sum([Milliseconds || #{<<"milliseconds">> := Milliseconds}
        <- mfw_db:find(<<"reading_time">>, #{<<"userId">> => Id}, #{})]).
