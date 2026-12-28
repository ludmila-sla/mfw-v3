-module(book_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([authoring/1, authorization/1, concurrency_and_order/1, visibility/1, pagination/1]).

all() -> [authoring, authorization, concurrency_and_order, visibility, pagination].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

meta() ->
    meta(#{}).

meta(Extra) ->
    maps:merge(#{title => <<"A Torre Sem Sinos">>, synopsis => <<"Um sino.">>,
        category => <<"Fantasia">>, tags => [<<"mistério"/utf8>>], age => <<"Livre">>,
        warnings => []}, Extra).

blocks() ->
    [#{id => <<"b1">>, text => <<"Primeiro.">>}, #{id => <<"b2">>, text => <<"Segundo.">>}].

publish(Author, Extra) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", meta(Extra)),
    Base = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Author, <<Base/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Base/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Chapter, #{title => <<"Um">>, version => 0, blocks => blocks()}),
    {200, _} = mfw_test:put(Author, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<Base/binary, "/publish">>, #{}),
    {Slug, Id}.

authoring(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    {Slug, Id} = publish(Ana, #{}),
    ?assertEqual(<<"a-torre-sem-sinos">>, Slug),
    Public = <<"/books/", Slug/binary, "/chapters/", Id/binary>>,
    {200, #{<<"blocks">> := [#{<<"id">> := <<"b1">>} | _]}} = mfw_test:get(anonymous, Public),
    ?assertMatch({200, #{<<"chapters">> := [#{<<"blockIds">> := [<<"b1">>, <<"b2">>]}]}},
        mfw_test:get(anonymous, <<"/books/", Slug/binary>>)),
    Own = <<"/me/books/", Slug/binary, "/chapters/", Id/binary>>,
    Edited = [#{id => <<"b1">>, text => <<"Mudou.">>}],
    {200, #{<<"status">> := <<"changed">>}} =
        mfw_test:put(Ana, Own, #{title => <<"Um">>, version => 1, blocks => Edited}),
    ?assertMatch({200, #{<<"blocks">> := [#{<<"text">> := <<"Primeiro.">>} | _]}},
        mfw_test:get(anonymous, Public)),
    {201, #{<<"slug">> := Other}} = mfw_test:post(Ana, "/me/books", meta()),
    ?assertNotEqual(Slug, Other),
    ?assertMatch({400, _}, mfw_test:post(Ana, <<"/me/books/", Other/binary, "/publish">>, #{})),
    ?assertMatch({400, _}, mfw_test:put(Ana, Own, #{title => <<"Um">>, version => 2,
        blocks => [#{id => <<"x">>, text => <<"a">>}, #{id => <<"x">>, text => <<"b">>}]})),
    ?assertMatch({204, _}, mfw_test:delete(Ana, Own)),
    ?assertMatch({404, _}, mfw_test:get(anonymous, <<"/books/", Slug/binary>>)).

authorization(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {Slug, Id} = publish(Ana, #{}),
    Own = <<"/me/books/", Slug/binary>>,
    ?assertMatch({403, _}, mfw_test:get(Bia, Own)),
    ?assertMatch({403, _}, mfw_test:put(Bia, <<Own/binary, "/chapters/", Id/binary>>,
        #{title => <<"x">>, version => 1, blocks => []})),
    ?assertMatch({401, _}, mfw_test:post(anonymous, "/me/books", meta())),
    {Mine, _} = publish(Bia, #{title => <<"Outra">>}),
    ?assertMatch({404, _},
        mfw_test:delete(Bia, <<"/me/books/", Mine/binary, "/chapters/", Id/binary>>)).

concurrency_and_order(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    {Slug, First} = publish(Ana, #{}),
    Own = <<"/me/books/", Slug/binary>>,
    Chapter = <<Own/binary, "/chapters/", First/binary>>,
    Save = #{title => <<"Um">>, version => 1, blocks => blocks()},
    ?assertMatch({200, _}, mfw_test:put(Ana, Chapter, Save)),
    ?assertMatch({409, _}, mfw_test:put(Ana, Chapter, Save)),
    {201, #{<<"id">> := Second}} =
        mfw_test:post(Ana, <<Own/binary, "/chapters">>, #{title => <<"Dois">>}),
    {200, #{<<"version">> := Version}} = mfw_test:get(Ana, Own),
    Order = <<Own/binary, "/order">>,
    ?assertMatch({400, _},
        mfw_test:put(Ana, Order, #{chapterIds => [Second], version => Version})),
    ?assertMatch({200, #{<<"chapters">> := [#{<<"id">> := Second}, #{<<"id">> := First}]}},
        mfw_test:put(Ana, Order, #{chapterIds => [Second, First], version => Version})),
    ?assertMatch({409, _},
        mfw_test:put(Ana, Order, #{chapterIds => [First, Second], version => Version})).

visibility(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Adult = mfw_test:user(<<"bia">>, #{<<"adultOptIn">> => true}),
    Child = mfw_test:user(<<"caio">>, #{<<"adultOptIn">> => true, <<"birthDate">> => <<"2015-01-01">>}),
    {Slug, Id} = publish(Ana, #{age => <<"18+">>}),
    Path = <<"/books/", Slug/binary>>,
    lists:foreach(fun(Who) ->
        ?assertMatch({403, _}, mfw_test:get(Who, Path)),
        ?assertMatch({403, _}, mfw_test:get(Who, <<Path/binary, "/chapters/", Id/binary>>)),
        ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Who, "/books"))
    end, [anonymous, Child]),
    ?assertMatch({200, _}, mfw_test:get(Adult, Path)),
    ?assertMatch({200, #{<<"items">> := [_]}}, mfw_test:get(Adult, "/books")),
    {201, #{<<"slug">> := Draft}} = mfw_test:post(Ana, "/me/books", meta(#{title => <<"R">>})),
    ?assertMatch({404, _}, mfw_test:get(anonymous, <<"/books/", Draft/binary>>)).

pagination(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Published = lists:sort([element(1, publish(Ana, #{title => Title}))
        || Title <- [<<"um">>, <<"dois">>, <<"tres">>]]),
    {200, #{<<"items">> := First, <<"nextCursor">> := Cursor}} =
        mfw_test:get(anonymous, "/books?limit=2"),
    {200, #{<<"items">> := Rest, <<"nextCursor">> := null}} =
        mfw_test:get(anonymous, <<"/books?limit=2&cursor=", Cursor/binary>>),
    ?assertEqual(Published, lists:sort([S || #{<<"slug">> := S} <- First ++ Rest])),
    ?assertMatch({400, _}, mfw_test:get(anonymous, "/books?cursor=zzz")).
