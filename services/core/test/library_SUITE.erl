-module(library_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([two_devices/1, favorites_and_bookmarks/1, lists_visibility/1]).

all() -> [two_devices, favorites_and_bookmarks, lists_visibility].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

published(Author) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", #{title => <<"Obra">>,
        synopsis => <<>>, category => <<"Contos">>, tags => [], age => <<"Livre">>, warnings => []}),
    Own = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Author, <<Own/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Own/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Chapter, #{title => <<"Um">>, version => 0,
        blocks => [#{id => <<"a">>, text => <<"Oi">>}, #{id => <<"b">>, text => <<"Fim">>}]}),
    {200, _} = mfw_test:put(Author, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<Own/binary, "/publish">>, #{}),
    {Slug, Id}.

two_devices(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    Phone = Bia#{token => mfw_session:create(maps:get(id, Bia))},
    {Slug, Chapter} = published(Ana),
    Path = <<"/me/progress/", Slug/binary>>,
    Position = fun(Block, Percent, At) ->
        #{chapterId => Chapter, blockId => Block, percent => Percent, readAt => At}
    end,
    ?assertMatch({404, _}, mfw_test:get(Bia, Path)),
    ?assertMatch({200, #{<<"blockId">> := <<"b">>}},
        mfw_test:put(Bia, Path, Position(<<"b">>, 80, <<"2026-01-02T10:00:00Z">>))),
    ?assertMatch({200, #{<<"blockId">> := <<"b">>, <<"percent">> := 80}},
        mfw_test:put(Phone, Path, Position(<<"a">>, 10, <<"2026-01-01T10:00:00Z">>))),
    ?assertMatch({200, #{<<"blockId">> := <<"a">>}},
        mfw_test:put(Phone, Path, Position(<<"a">>, 10, <<"2099-01-01T00:00:00Z">>))),
    {200, #{<<"readAt">> := Clamped}} = mfw_test:get(Bia, Path),
    ?assert(Clamped < <<"2099">>),
    ?assertMatch({200, #{<<"items">> := [#{<<"blockId">> := <<"a">>}]}},
        mfw_test:get(Bia, "/me/progress")),
    ?assertMatch({200, #{<<"items">> := [#{<<"chapterId">> := Chapter, <<"chapterNumber">> := 1}]}},
        mfw_test:get(Bia, "/me/history")),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Ana, "/me/progress")),
    ?assertMatch({400, _},
        mfw_test:put(Bia, Path, Position(<<"zz">>, 1, <<"2026-01-01T10:00:00Z">>))),
    ?assertMatch({400, _}, mfw_test:put(Bia, Path, Position(<<"a">>, 1, <<"ontem">>))),
    ?assertMatch({401, _}, mfw_test:get(anonymous, "/me/progress")).

favorites_and_bookmarks(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {Slug, Chapter} = published(Ana),
    Favorite = <<"/me/favorites/", Slug/binary>>,
    ?assertMatch({204, _}, mfw_test:put(Bia, Favorite, #{})),
    ?assertMatch({204, _}, mfw_test:put(Bia, Favorite, #{})),
    ?assertMatch({200, #{<<"favorite">> := true}}, mfw_test:get(Bia, Favorite)),
    ?assertMatch({200, #{<<"items">> := [#{<<"slug">> := Slug}]}},
        mfw_test:get(Bia, "/me/favorites")),
    Marks = <<"/me/bookmarks/", Slug/binary>>,
    Mark = <<Marks/binary, "/", Chapter/binary, "/b">>,
    ?assertMatch({204, _}, mfw_test:put(Bia, Mark, #{})),
    ?assertMatch({204, _}, mfw_test:put(Bia, Mark, #{})),
    ?assertMatch({200, #{<<"items">> := [#{<<"blockId">> := <<"b">>}]}},
        mfw_test:get(Bia, Marks)),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Ana, Marks)),
    {200, _} = mfw_test:put(Ana, <<"/me/books/", Slug/binary, "/archive">>, #{}),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Bia, "/me/favorites")),
    ?assertMatch({204, _}, mfw_test:delete(Bia, Mark)),
    ?assertMatch({204, _}, mfw_test:delete(Bia, Favorite)),
    ?assertMatch({200, #{<<"favorite">> := false}}, mfw_test:get(Bia, Favorite)).

lists_visibility(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {Slug, _} = published(Ana),
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Bia, "/me/lists", #{name => <<"Ler depois">>, public => false}),
    Own = <<"/me/lists/", Id/binary>>,
    Books = <<Own/binary, "/books">>,
    Entry = <<Books/binary, "/", Slug/binary>>,
    Shared = <<"/lists/", Id/binary>>,
    ?assertMatch({204, _}, mfw_test:put(Bia, Entry, #{})),
    ?assertMatch({204, _}, mfw_test:put(Bia, Entry, #{})),
    ?assertMatch({200, #{<<"items">> := [#{<<"bookCount">> := 1}]}},
        mfw_test:get(Bia, "/me/lists")),
    ?assertMatch({404, _}, mfw_test:get(anonymous, Shared)),
    ?assertMatch({404, _}, mfw_test:get(Ana, Shared)),
    ?assertMatch({404, _}, mfw_test:get(Ana, Books)),
    ?assertMatch({404, _}, mfw_test:put(Ana, Entry, #{})),
    ?assertMatch({404, _}, mfw_test:delete(Ana, Own)),
    ?assertMatch({200, _}, mfw_test:get(Bia, Shared)),
    {200, _} = mfw_test:put(Bia, Own, #{name => <<"Aberta">>, public => true}),
    ?assertMatch({200, #{<<"books">> := [#{<<"slug">> := Slug}],
        <<"owner">> := #{<<"username">> := <<"bia">>}}}, mfw_test:get(anonymous, Shared)),
    ?assertMatch({204, _}, mfw_test:delete(Bia, Entry)),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Bia, Books)),
    ?assertMatch({204, _}, mfw_test:delete(Bia, Own)),
    ?assertMatch({404, _}, mfw_test:get(anonymous, Shared)).
