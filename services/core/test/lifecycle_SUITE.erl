-module(lifecycle_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([archive/1, cancel_on_day_29/1, purge_on_day_30/1]).

-define(DAY, 86400).

all() -> [archive, cancel_on_day_29, purge_on_day_30].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    at(0),
    Config.

end_per_testcase(_Case, _Config) ->
    ok = application:unset_env(mfw_core, clock),
    mfw_test:stop().

at(Days) ->
    application:set_env(mfw_core, clock, fun() -> 1800000000 + Days * ?DAY end).

published(Author) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", #{title => <<"Obra">>,
        synopsis => <<>>, category => <<"Contos">>, tags => [], age => <<"Livre">>, warnings => []}),
    Own = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Author, <<Own/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Own/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Chapter,
        #{title => <<"Um">>, version => 0, blocks => [#{id => <<"b">>, text => <<"Oi">>}]}),
    {200, _} = mfw_test:put(Author, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<Own/binary, "/publish">>, #{}),
    {Own, <<"/books/", Slug/binary>>}.

archive(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {Own, Public} = published(Ana),
    Archive = <<Own/binary, "/archive">>,
    ?assertMatch({403, _}, mfw_test:put(Bia, Archive, #{})),
    ?assertMatch({200, #{<<"state">> := <<"archived">>}}, mfw_test:put(Ana, Archive, #{})),
    ?assertMatch({404, _}, mfw_test:get(anonymous, Public)),
    ?assertMatch({409, _}, mfw_test:put(Ana, Archive, #{})),
    ?assertMatch({200, #{<<"state">> := <<"published">>}}, mfw_test:delete(Ana, Archive)),
    ?assertMatch({200, _}, mfw_test:get(anonymous, Public)).

cancel_on_day_29(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    {Own, Public} = published(Ana),
    Deletion = <<Own/binary, "/deletion">>,
    ?assertMatch({200, #{<<"state">> := <<"deleted">>, <<"deleteAt">> := <<_/binary>>}},
        mfw_test:put(Ana, Deletion, #{})),
    ?assertMatch({404, _}, mfw_test:get(anonymous, Public)),
    ?assertMatch({409, _}, mfw_test:post(Ana, <<Own/binary, "/chapters">>, #{title => <<"x">>})),
    at(29),
    ok = mfw_jobs:run(),
    ?assertMatch({200, #{<<"state">> := <<"published">>, <<"deleteAt">> := null}},
        mfw_test:delete(Ana, Deletion)),
    ?assertMatch({200, _}, mfw_test:get(anonymous, Public)).

purge_on_day_30(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    {Own, _} = published(Ana),
    Deletion = <<Own/binary, "/deletion">>,
    {200, _} = mfw_test:put(Ana, Deletion, #{}),
    at(30),
    ?assertMatch({409, _}, mfw_test:delete(Ana, Deletion)),
    ok = mfw_jobs:run(),
    ok = mfw_jobs:run(),
    ?assertMatch({404, _}, mfw_test:get(Ana, Own)),
    ?assertEqual(0, mfw_db:count(<<"chapters">>, #{})),
    ?assertEqual(1, mfw_db:count(<<"audit">>, #{<<"action">> => <<"book.purged">>})).
