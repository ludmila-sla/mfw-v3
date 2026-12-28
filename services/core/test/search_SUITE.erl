-module(search_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([accents_and_fields/1, archived_and_pages/1]).

all() -> [accents_and_fields, archived_and_pages].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

published(Author, Title, Category, Tags) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", #{title => Title,
        synopsis => <<>>, category => Category, tags => Tags, age => <<"Livre">>,
        warnings => []}),
    Own = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Author, <<Own/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Own/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Chapter,
        #{title => <<"Um">>, version => 0, blocks => [#{id => <<"a">>, text => <<"Oi">>}]}),
    {200, _} = mfw_test:put(Author, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<Own/binary, "/publish">>, #{}),
    Slug.

found(Query) ->
    {200, #{<<"items">> := Items}} = mfw_test:get(anonymous, ["/books?", Query]),
    lists:sort([Slug || #{<<"slug">> := Slug} <- Items]).

accents_and_fields(_Config) ->
    Caio = mfw_test:user(<<"caio">>, #{<<"name">> => <<"Cáio Meireles"/utf8>>}),
    Orbit = published(Caio, <<"Órbita Baixa"/utf8>>, <<"Contos">>, [<<"Espaço"/utf8>>]),
    ?assertEqual([Orbit], found("q=orbita")),
    ?assertEqual([Orbit], found("q=%C3%93RBITA")),
    ?assertEqual([Orbit], found("q=espaco")),
    ?assertEqual([Orbit], found("q=caio+meireles")),
    ?assertEqual([Orbit], found("q=orbita+caio")),
    ?assertEqual([], found("q=orbita+nina")),
    ?assertEqual([], found("q=.*zz")),
    ?assertEqual([Orbit], found("q=orb&category=Contos")),
    ?assertEqual([], found("q=orb&category=Poesia")).

archived_and_pages(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    First = published(Ana, <<"Mar um">>, <<"Contos">>, []),
    Second = published(Ana, <<"Mar dois">>, <<"Contos">>, []),
    {200, #{<<"items">> := [#{<<"slug">> := A}], <<"nextCursor">> := Cursor}} =
        mfw_test:get(anonymous, "/books?q=mar&limit=1"),
    {200, #{<<"items">> := [#{<<"slug">> := B}], <<"nextCursor">> := null}} =
        mfw_test:get(anonymous, ["/books?q=mar&limit=1&cursor=", Cursor]),
    ?assertEqual(lists:sort([First, Second]), lists:sort([A, B])),
    {200, _} = mfw_test:put(Ana, <<"/me/books/", First/binary, "/archive">>, #{}),
    ?assertEqual([Second], found("q=mar")).
