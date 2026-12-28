-module(activity_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([repeated_event/1, fan_out_and_feed/1, comment_notifications/1, preferences/1, ratings/1]).

all() -> [repeated_event, fan_out_and_feed, comment_notifications, preferences, ratings].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

repeated_event(_Config) ->
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    {204, _} = mfw_test:put(Bia, "/me/following/ana", #{}),
    {204, _} = mfw_test:put(Bia, "/me/following/ana", #{}),
    [_] = wait_for(Ana, 1),
    Event = #{<<"type">> => <<"follower.added">>,
        <<"data">> => #{<<"followerId">> => maps:get(id, Bia), <<"authorId">> => maps:get(id, Ana)}},
    ok = mfw_events:handle(Event),
    ok = mfw_events:handle(Event),
    ?assertMatch({200, #{<<"items">> := [#{<<"type">> := <<"follower">>,
        <<"actor">> := #{<<"username">> := <<"bia">>}}], <<"unread">> := 1}},
        mfw_test:get(Ana, "/me/notifications")),
    {204, _} = mfw_test:post(Ana, "/me/notifications/read", #{}),
    ?assertMatch({200, #{<<"unread">> := 0}}, mfw_test:get(Ana, "/me/notifications")).

fan_out_and_feed(_Config) ->
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    {204, _} = mfw_test:put(Bia, "/me/following/ana", #{}),
    {Slug, _} = publish(Ana, <<"Obra">>),
    ?assertMatch([#{<<"type">> := <<"book">>, <<"book">> := #{<<"slug">> := Slug}}], wait_for(Bia, 1)),
    {204, _} = mfw_test:put(Bia, <<"/me/favorites/", Slug/binary>>, #{}),
    add_chapter(Ana, Slug),
    ?assertMatch([#{<<"type">> := <<"chapter">>, <<"chapter">> := #{<<"title">> := <<"Dois">>}}, _],
        wait_for(Bia, 2)),
    {200, #{<<"items">> := Feed}} = mfw_test:get(Bia, "/me/feed"),
    ?assertMatch([#{<<"type">> := <<"chapter">>}, #{<<"type">> := <<"book">>}], Feed),
    {204, _} = mfw_test:put(Bia, "/me/blocks/ana", #{}),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Bia, "/me/feed")),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Bia, "/me/notifications")).

comment_notifications(_Config) ->
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    Caio = mfw_test:user(<<"caio">>),
    {Slug, Chapter} = publish(Ana, <<"Obra">>),
    Path = <<"/books/", Slug/binary, "/chapters/", Chapter/binary, "/comments">>,
    {201, #{<<"id">> := First}} = mfw_test:post(Bia, Path, #{text => <<"Oi">>, spoiler => false}),
    {201, _} = mfw_test:post(Caio, Path, #{text => <<"Sim">>, spoiler => false, parentId => First}),
    Like = <<"/comments/", First/binary, "/like">>,
    {204, _} = mfw_test:put(Caio, Like, #{}),
    {204, _} = mfw_test:delete(Caio, Like),
    {204, _} = mfw_test:put(Caio, Like, #{}),
    ?assertEqual([<<"like">>, <<"reply">>], types(wait_for(Bia, 2))),
    ?assertEqual([<<"comment">>, <<"comment">>], types(wait_for(Ana, 2))),
    ok = mfw_test:wait_until(fun() -> mfw_outbox:pending(10) =:= [] end),
    timer:sleep(200),
    ?assertEqual(2, length(wait_for(Bia, 2))).

preferences(_Config) ->
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    Wanted = #{followers => false, comments => true, likes => true, chapters => true, books => true},
    {204, _} = mfw_test:put(Ana, "/me/notification-preferences", Wanted),
    ?assertMatch({200, #{<<"followers">> := false}},
        mfw_test:get(Ana, "/me/notification-preferences")),
    ?assertMatch({400, _}, mfw_test:put(Ana, "/me/notification-preferences", #{})),
    ok = mfw_events:handle(#{<<"type">> => <<"follower.added">>,
        <<"data">> => #{<<"followerId">> => maps:get(id, Bia), <<"authorId">> => maps:get(id, Ana)}}),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Ana, "/me/notifications")).

ratings(_Config) ->
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    Caio = mfw_test:user(<<"caio">>),
    {Slug, _} = publish(Ana, <<"Obra">>),
    Mine = <<"/me/ratings/", Slug/binary>>,
    Book = <<"/books/", Slug/binary>>,
    ?assertMatch({403, _}, mfw_test:put(Ana, Mine, #{stars => 5})),
    ?assertMatch({400, _}, mfw_test:put(Bia, Mine, #{stars => 6})),
    {204, _} = mfw_test:put(Bia, Mine, #{stars => 5}),
    {204, _} = mfw_test:put(Bia, Mine, #{stars => 4}),
    {204, _} = mfw_test:put(Caio, Mine, #{stars => 1}),
    ?assertMatch({200, #{<<"rating">> := 2.5}}, mfw_test:get(anonymous, Book)),
    ?assertMatch({200, #{<<"stars">> := 4}}, mfw_test:get(Bia, Mine)),
    {204, _} = mfw_test:delete(Caio, Mine),
    {204, _} = mfw_test:delete(Caio, Mine),
    ?assertMatch({200, #{<<"rating">> := 4.0}}, mfw_test:get(anonymous, Book)).

types(Items) ->
    lists:sort([Type || #{<<"type">> := Type} <- Items]).

wait_for(User, Count) ->
    ok = mfw_test:wait_until(fun() ->
        {200, #{<<"items">> := Items}} = mfw_test:get(User, "/me/notifications"),
        length(Items) >= Count
    end),
    {200, #{<<"items">> := Items}} = mfw_test:get(User, "/me/notifications"),
    Items.

publish(Author, Title) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", #{title => Title,
        synopsis => <<>>, category => <<"Contos">>, tags => [], age => <<"Livre">>, warnings => []}),
    Chapter = chapter(Author, Slug, <<"Um">>),
    {200, _} = mfw_test:post(Author, <<"/me/books/", Slug/binary, "/publish">>, #{}),
    {Slug, Chapter}.

add_chapter(Author, Slug) ->
    _ = chapter(Author, Slug, <<"Dois">>),
    ok.

chapter(Author, Slug, Title) ->
    Own = <<"/me/books/", Slug/binary, "/chapters">>,
    {201, #{<<"id">> := Id}} = mfw_test:post(Author, Own, #{title => Title}),
    Path = <<Own/binary, "/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Path,
        #{title => Title, version => 0, blocks => [#{id => <<"a">>, text => <<"Oi">>}]}),
    {200, _} = mfw_test:put(Author, <<Path/binary, "/publication">>, #{}),
    Id.
