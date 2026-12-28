-module(social_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([follow/1, block/1, suggestions/1]).

all() -> [follow, block, suggestions].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

follow(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    ?assertMatch({204, _}, mfw_test:put(Bia, "/me/following/ana", #{})),
    ?assertMatch({204, _}, mfw_test:put(Bia, "/me/following/ana", #{})),
    ?assertMatch({200, #{<<"followers">> := 1, <<"following">> := 0}},
        mfw_test:get(anonymous, "/authors/ana")),
    ?assertMatch({200, #{<<"following">> := 1}}, mfw_test:get(anonymous, "/authors/bia")),
    ?assertMatch({409, _}, mfw_test:put(Ana, "/me/following/ana", #{})),
    ?assertMatch({404, _}, mfw_test:put(Ana, "/me/following/ninguem", #{})),
    ?assertMatch({401, _}, mfw_test:put(anonymous, "/me/following/ana", #{})),
    ?assertMatch({204, _}, mfw_test:delete(Bia, "/me/following/ana")),
    ?assertMatch({200, #{<<"followers">> := 0}}, mfw_test:get(anonymous, "/authors/ana")).

block(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {204, _} = mfw_test:put(Bia, "/me/following/ana", #{}),
    {204, _} = mfw_test:put(Ana, "/me/following/bia", #{}),
    ?assertMatch({204, _}, mfw_test:put(Ana, "/me/blocks/bia", #{})),
    ?assertMatch({204, _}, mfw_test:put(Ana, "/me/blocks/bia", #{})),
    ?assertMatch({200, #{<<"followers">> := 0, <<"following">> := 0}},
        mfw_test:get(anonymous, "/authors/ana")),
    ?assertMatch({403, _}, mfw_test:put(Bia, "/me/following/ana", #{})),
    ?assertMatch({403, _}, mfw_test:put(Ana, "/me/following/bia", #{})),
    ?assertMatch({200, #{<<"blocked">> := true}}, mfw_test:get(Ana, "/me/relations/bia")),
    ?assertMatch({200, #{<<"blocked">> := false}}, mfw_test:get(Bia, "/me/relations/ana")),
    ?assertMatch({200, #{<<"items">> := [#{<<"username">> := <<"bia">>}]}},
        mfw_test:get(Ana, "/me/blocks")),
    ?assertMatch({204, _}, mfw_test:delete(Ana, "/me/blocks/bia")),
    ?assertMatch({204, _}, mfw_test:put(Bia, "/me/following/ana", #{})).

suggestions(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Ana, "/me/books", #{title => <<"Obra">>,
        synopsis => <<>>, category => <<"Contos">>, tags => [], age => <<"Livre">>, warnings => []}),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(anonymous, "/authors")),
    Own = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Ana, <<Own/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Own/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Ana, Chapter,
        #{title => <<"Um">>, version => 0, blocks => [#{id => <<"a">>, text => <<"Oi">>}]}),
    {200, _} = mfw_test:put(Ana, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Ana, <<Own/binary, "/publish">>, #{}),
    ?assertMatch({200, #{<<"items">> := [#{<<"username">> := <<"ana">>}]}},
        mfw_test:get(Bia, "/authors")),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Ana, "/authors")),
    {204, _} = mfw_test:put(Bia, "/me/following/ana", #{}),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Bia, "/authors")).
