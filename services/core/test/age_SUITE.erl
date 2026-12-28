-module(age_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([minimum_age/1, opt_in/1, adult_content_hidden/1]).

all() -> [minimum_age, opt_in, adult_content_hidden].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

minimum_age(_Config) ->
    #{id := Id} = mfw_test:user(<<"ana">>, #{<<"status">> => <<"pending">>}),
    ?assertMatch({invalid, #{birthDate := _}},
        mfw_account:register(Id, <<"nova">>, <<"Nova">>, years_ago(12))).

opt_in(_Config) ->
    Minor = mfw_test:user(<<"leo">>, #{<<"birthDate">> => years_ago(17)}),
    Adult = mfw_test:user(<<"ana">>),
    ?assertMatch({403, _}, mfw_test:put(Minor, "/me/adult-content", #{enabled => true})),
    ?assertMatch({200, #{<<"adultEligible">> := false}}, mfw_test:get(Minor, "/me")),
    ?assertMatch({204, _}, mfw_test:put(Adult, "/me/adult-content", #{enabled => true})),
    ?assertMatch({200, #{<<"adultContent">> := true}}, mfw_test:get(Adult, "/me")),
    ?assertMatch({400, #{<<"fields">> := #{<<"age">> := _}}},
        mfw_test:post(Minor, "/me/books", meta(<<"18+">>))).

adult_content_hidden(_Config) ->
    Author = mfw_test:user(<<"ana">>),
    Minor = mfw_test:user(<<"leo">>,
        #{<<"birthDate">> => years_ago(17), <<"adultOptIn">> => true}),
    Plain = mfw_test:user(<<"bia">>),
    Adult = mfw_test:user(<<"caio">>, #{<<"adultOptIn">> => true}),
    [{204, _} = mfw_test:put(Who, "/me/following/ana", #{}) || Who <- [Minor, Plain, Adult]],
    {Slug, Chapter} = publish(Author),
    Book = <<"/books/", Slug/binary>>,
    Read = <<Book/binary, "/chapters/", Chapter/binary>>,
    ok = mfw_test:wait_until(fun() -> items(Adult, "/me/notifications") =/= [] end),
    [begin
        ?assertEqual([], items(Who, "/books")),
        ?assertEqual([], items(Who, "/books?q=obra")),
        ?assertEqual([], items(Who, "/books?author=ana")),
        ?assertEqual([], items(Who, "/authors")),
        ?assertMatch({403, _}, mfw_test:get(Who, Book)),
        ?assertMatch({403, _}, mfw_test:get(Who, Read)),
        ?assertMatch({403, _}, mfw_test:get(Who, <<Read/binary, "/comments">>))
    end || Who <- [anonymous, Minor, Plain]],
    [begin
        ?assertEqual([], items(Who, "/me/feed")),
        ?assertMatch({403, _}, mfw_test:put(Who, <<"/me/favorites/", Slug/binary>>, #{})),
        ?assertMatch({403, _},
            mfw_test:put(Who, <<"/me/ratings/", Slug/binary>>, #{stars => 5})),
        ?assertEqual([], [Item || #{<<"book">> := _} = Item <- items(Who, "/me/notifications")])
    end || Who <- [Minor, Plain]],
    ?assertMatch([_], items(Adult, "/books")),
    ?assertMatch([_], items(Adult, "/me/feed")),
    ?assertMatch({200, _}, mfw_test:get(Adult, Read)),
    ?assertMatch({204, _}, mfw_test:put(Adult, <<"/me/favorites/", Slug/binary>>, #{})),
    {204, _} = mfw_test:put(Adult, "/me/adult-content", #{enabled => false}),
    ?assertEqual([], items(Adult, "/me/favorites")),
    ?assertEqual([], items(Adult, "/me/feed")).

publish(Author) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", meta(<<"18+">>)),
    Base = <<"/me/books/", Slug/binary>>,
    {201, #{<<"id">> := Id}} =
        mfw_test:post(Author, <<Base/binary, "/chapters">>, #{title => <<"Um">>}),
    Chapter = <<Base/binary, "/chapters/", Id/binary>>,
    {200, _} = mfw_test:put(Author, Chapter, #{title => <<"Um">>, version => 0,
        blocks => [#{id => <<"p1">>, text => <<"Texto">>}]}),
    {200, _} = mfw_test:put(Author, <<Chapter/binary, "/publication">>, #{}),
    {200, _} = mfw_test:post(Author, <<Base/binary, "/publish">>, #{}),
    {Slug, Id}.

items(Who, Path) ->
    {200, #{<<"items">> := Items}} = mfw_test:get(Who, Path),
    Items.

meta(Age) ->
    #{title => <<"Obra">>, synopsis => <<"S">>, category => <<"Fantasia">>, tags => [],
        age => Age, warnings => []}.

years_ago(Years) ->
    {{Year, _, _}, _} = calendar:universal_time(),
    iolist_to_binary(io_lib:format("~b-01-01", [Year - Years])).
