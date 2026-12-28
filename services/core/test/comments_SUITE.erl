-module(comments_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([thread/1, deletion/1, likes/1, changed/1, blocked/1, markup/1]).

all() -> [thread, deletion, likes, changed, blocked, markup].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

thread(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {Path, _} = book(Ana, <<"Obra">>),
    ?assertMatch({401, _}, mfw_test:post(anonymous, Path, comment(<<"Oi">>))),
    ?assertMatch({400, _},
        mfw_test:post(Bia, Path, (comment(<<"Oi">>))#{blockId => <<"nada">>})),
    {201, #{<<"id">> := Root, <<"spoiler">> := true, <<"blockId">> := <<"a">>}} =
        mfw_test:post(Bia, Path, (comment(<<"Fim!">>))#{blockId => <<"a">>, spoiler => true}),
    {201, #{<<"id">> := Reply, <<"byBookAuthor">> := true}} =
        mfw_test:post(Ana, Path, (comment(<<"Obrigada">>))#{parentId => Root}),
    ?assertMatch({400, _},
        mfw_test:post(Bia, Path, (comment(<<"Fundo">>))#{parentId => Reply})),
    ?assertMatch({200, #{<<"total">> := 2, <<"blockCounts">> := #{<<"a">> := 2},
            <<"items">> := [#{<<"id">> := Root, <<"canDelete">> := false,
                <<"replies">> := [#{<<"id">> := Reply}]}]}},
        mfw_test:get(anonymous, Path)),
    ?assertMatch({200, #{<<"items">> := []}},
        mfw_test:get(anonymous, <<Path/binary, "?block=b">>)).

deletion(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    Caio = mfw_test:user(<<"caio">>),
    {Path, _} = book(Ana, <<"Obra">>),
    {_, _} = book(Caio, <<"Outra">>),
    {201, #{<<"id">> := Root}} = mfw_test:post(Bia, Path, comment(<<"Oi">>)),
    {201, _} = mfw_test:post(Caio, Path, (comment(<<"Olá"/utf8>>))#{parentId => Root}),
    ?assertMatch({403, _}, mfw_test:delete(Caio, <<"/comments/", Root/binary>>)),
    ?assertMatch({204, _}, mfw_test:delete(Ana, <<"/comments/", Root/binary>>)),
    ?assertMatch({404, _}, mfw_test:delete(Ana, <<"/comments/", Root/binary>>)),
    ?assertMatch({200, #{<<"total">> := 0}}, mfw_test:get(anonymous, Path)).

likes(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {Path, _} = book(Ana, <<"Obra">>),
    {201, #{<<"id">> := Id}} = mfw_test:post(Ana, Path, comment(<<"Oi">>)),
    Like = <<"/comments/", Id/binary, "/like">>,
    Parent = self(),
    Pids = [spawn_link(fun() -> Parent ! {self(), mfw_test:put(Bia, Like, #{})} end)
        || _ <- lists:seq(1, 8)],
    [receive {Pid, Result} -> ?assertMatch({204, _}, Result) end || Pid <- Pids],
    ?assertMatch({200, #{<<"items">> := [#{<<"likes">> := 1, <<"liked">> := true}]}},
        mfw_test:get(Bia, Path)),
    {204, _} = mfw_test:delete(Bia, Like),
    {204, _} = mfw_test:delete(Bia, Like),
    ?assertMatch({200, #{<<"items">> := [#{<<"likes">> := 0, <<"liked">> := false}]}},
        mfw_test:get(Bia, Path)).

changed(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    {Path, Chapter} = book(Ana, <<"Obra">>),
    {201, _} = mfw_test:post(Ana, Path, (comment(<<"Nota">>))#{blockId => <<"a">>}),
    ?assertMatch({200, #{<<"items">> := [#{<<"changed">> := false}]}},
        mfw_test:get(anonymous, Path)),
    {200, _} = mfw_test:put(Ana, Chapter,
        #{title => <<"Um">>, version => 1, blocks => [#{id => <<"a">>, text => <<"Outro">>}]}),
    {200, _} = mfw_test:put(Ana, <<Chapter/binary, "/publication">>, #{}),
    ?assertMatch({200, #{<<"items">> := [#{<<"changed">> := true}]}},
        mfw_test:get(anonymous, Path)).

blocked(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    Caio = mfw_test:user(<<"caio">>),
    {Path, _} = book(Ana, <<"Obra">>),
    {201, #{<<"id">> := Id}} = mfw_test:post(Caio, Path, comment(<<"Oi">>)),
    {204, _} = mfw_test:put(Caio, "/me/blocks/bia", #{}),
    ?assertMatch({403, _}, mfw_test:post(Bia, Path, (comment(<<"Ei">>))#{parentId => Id})),
    ?assertMatch({403, _}, mfw_test:put(Bia, <<"/comments/", Id/binary, "/like">>, #{})),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Bia, Path)),
    {204, _} = mfw_test:put(Ana, "/me/blocks/bia", #{}),
    ?assertMatch({403, _}, mfw_test:post(Bia, Path, comment(<<"Ei">>))).

markup(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    {Path, _} = book(Ana, <<"Obra">>),
    Text = <<"<script>alert(1)</script>">>,
    {201, #{<<"text">> := Text}} = mfw_test:post(Ana, Path, comment(Text)),
    ?assertMatch({200, #{<<"items">> := [#{<<"text">> := Text}]}},
        mfw_test:get(anonymous, Path)),
    ?assertMatch({400, _}, mfw_test:post(Ana, Path, comment(<<"   ">>))),
    ?assertMatch({400, _}, mfw_test:post(Ana, Path, comment(binary:copy(<<"a">>, 2001)))).

comment(Text) ->
    #{text => Text, spoiler => false}.

book(Author, Title) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", #{title => Title,
        synopsis => <<>>, category => <<"Contos">>, tags => [], age => <<"Livre">>, warnings => []}),
    Own = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Author, <<Own/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Own/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Chapter,
        #{title => <<"Um">>, version => 0, blocks => [#{id => <<"a">>, text => <<"Oi">>}]}),
    {200, _} = mfw_test:put(Author, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<Own/binary, "/publish">>, #{}),
    {<<"/books/", Slug/binary, "/chapters/", Id/binary, "/comments">>, Chapter}.
