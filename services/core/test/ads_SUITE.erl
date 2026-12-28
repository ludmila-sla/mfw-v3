-module(ads_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([rules/1]).

all() ->
    [rules].

init_per_suite(Config) ->
    true = os:putenv("MFW_MONGO_DATABASE", "mfw_test_ads"),
    ok = mfw_test:start(),
    Config.

end_per_suite(_Config) ->
    ok = mfw_test:stop(),
    true = os:unsetenv("MFW_MONGO_DATABASE"),
    ok.

rules(_Config) ->
    Author = mfw_test:user(<<"adauthor">>),
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", #{title => <<"Obra">>,
        synopsis => <<"S">>, category => <<"Fantasia">>, tags => [], age => <<"Livre">>,
        warnings => []}),
    Chapters = [publish(Author, Slug) || _ <- lists:seq(1, 4)],
    {200, _} = mfw_test:post(Author, <<"/me/books/", Slug/binary, "/publish">>, #{}),
    Reader = mfw_test:user(<<"adreader">>),
    ?assertEqual([false, false, true, false], [show(Reader, Slug, Id) || Id <- Chapters]),
    ?assertMatch({200, #{<<"show">> := true}}, mfw_test:get(Reader, "/ads?placement=search")),
    Third = lists:nth(3, Chapters),
    #{id := ReaderId} = Reader,
    ok = mfw_premium:handle(#{<<"type">> => <<"subscription.updated">>, <<"data">> => #{
        <<"userId">> => ReaderId, <<"premiumUntil">> => mfw_clock:now_ms() + 60000,
        <<"version">> => 1}}),
    ?assertEqual(false, show(Reader, Slug, Third)),
    ?assertMatch({200, #{<<"show">> := false}}, mfw_test:get(Reader, "/ads?placement=search")),
    _ = mfw_db:update(<<"books">>, #{<<"slug">> => Slug},
        #{<<"$set">> => #{<<"age">> => <<"18+">>}}),
    ?assertEqual(false, show(Author, Slug, Third)),
    ?assertMatch({400, _}, mfw_test:get(Reader, "/ads?placement=banner")),
    ?assertMatch({404, _}, mfw_test:get(Author, path(Slug, <<"nope">>))).

publish(Author, Slug) ->
    {201, #{<<"id">> := Id}} = mfw_test:post(Author,
        <<"/me/books/", Slug/binary, "/chapters">>, #{title => <<"Um">>}),
    Path = <<"/me/books/", Slug/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Path, #{title => <<"Um">>,
        blocks => [#{id => <<"p1">>, text => <<"Texto">>}], version => 0}),
    {200, _} = mfw_test:put(Author, <<Path/binary, "/publication">>, #{}),
    Id.

path(Slug, Chapter) ->
    <<"/ads?placement=reader&book=", Slug/binary, "&chapter=", Chapter/binary>>.

show(Who, Slug, Chapter) ->
    {200, #{<<"show">> := Show}} = mfw_test:get(Who, path(Slug, Chapter)),
    Show.
