-module(privacy_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([export_returns_own_data/1, deletion_is_reversible/1, purge_erases_personal_data/1]).
-export([cancel_restores_each_book_state/1, export_is_not_truncated/1, purge_erases_blocked_books/1,
    failing_item_does_not_stop_purge/1, repeated_request_schedules_books/1]).

all() ->
    [export_returns_own_data, deletion_is_reversible, purge_erases_personal_data,
        cancel_restores_each_book_state, export_is_not_truncated, purge_erases_blocked_books,
        failing_item_does_not_stop_purge, repeated_request_schedules_books].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

export_returns_own_data(_) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    ?assertMatch({204, _}, mfw_test:put(Ana, "/me/following/bia", #{})),
    ?assertMatch({401, _}, mfw_test:get(anonymous, "/me/export")),
    {200, Data} = mfw_test:get(Ana, "/me/export"),
    ?assertMatch(#{<<"account">> := #{<<"email">> := <<"ana@example.com">>},
        <<"following">> := [_]}, Data),
    ?assertNot(is_map_key(<<"googleSub">>, maps:get(<<"account">>, Data))),
    {200, Other} = mfw_test:get(Bia, "/me/export"),
    ?assertMatch(#{<<"following">> := []}, Other).

deletion_is_reversible(_) ->
    Ana = mfw_test:user(<<"ana">>),
    ?assertMatch({409, _}, mfw_test:delete(Ana, "/me/deletion")),
    {200, #{<<"deleteAt">> := At}} = mfw_test:post(Ana, "/me/deletion", #{}),
    ?assertMatch({200, #{<<"deleteAt">> := At}}, mfw_test:post(Ana, "/me/deletion", #{})),
    ?assertMatch({200, #{<<"deleteAt">> := At}}, mfw_test:get(Ana, "/me")),
    ?assertEqual(1, mfw_db:count(<<"outbox">>,
        #{<<"type">> => <<"account.deletion_requested">>})),
    ?assertMatch({204, _}, mfw_test:delete(Ana, "/me/deletion")),
    ?assertMatch({200, #{<<"deleteAt">> := null}}, mfw_test:get(Ana, "/me")).

purge_erases_personal_data(_) ->
    #{id := Id} = Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    ?assertMatch({204, _}, mfw_test:put(Ana, "/me/following/bia", #{})),
    ?assertMatch({204, _}, mfw_test:put(Bia, "/me/following/ana", #{})),
    {200, _} = mfw_test:post(Ana, "/me/deletion", #{}),
    ok = mfw_privacy:purge(),
    ?assertMatch({200, _}, mfw_test:get(Ana, "/me")),
    {ok, _} = mfw_users:set(Id, #{<<"deleteAt">> => mfw_clock:now() - 1}),
    ok = mfw_privacy:purge(),
    ?assertMatch({401, _}, mfw_test:get(Ana, "/me")),
    ?assertEqual(0, mfw_db:count(<<"follows">>, #{})),
    User = mfw_users:get(Id),
    ?assertMatch(#{<<"status">> := <<"deleted">>, <<"roles">> := []}, User),
    ?assertEqual([], [Key || Key <- [<<"email">>, <<"googleSub">>, <<"birthDate">>],
        is_map_key(Key, User)]),
    ?assertMatch({404, _}, mfw_test:get(Bia, "/authors/ana")).

cancel_restores_each_book_state(_) ->
    #{id := Id} = Ana = mfw_test:user(<<"ana">>),
    ok = book(Id, <<"d">>, #{<<"state">> => <<"draft">>}),
    ok = book(Id, <<"p">>, #{<<"state">> => <<"published">>}),
    ok = book(Id, <<"a">>, #{<<"state">> => <<"archived">>,
        <<"previousState">> => <<"published">>}),
    ok = mfw_db:insert(<<"chapters">>, #{<<"_id">> => <<"c">>, <<"bookId">> => <<"p">>,
        <<"published">> => #{}}),
    1 = mfw_db:update(<<"books">>, #{<<"_id">> => <<"p">>},
        #{<<"$set">> => #{<<"chapterOrder">> => [<<"c">>]}}),
    {200, _} = mfw_test:post(Ana, "/me/deletion", #{}),
    ?assertEqual(3, mfw_db:count(<<"books">>, #{<<"state">> => <<"deleted">>})),
    ?assertMatch({204, _}, mfw_test:delete(Ana, "/me/deletion")),
    ?assertMatch(#{<<"state">> := <<"draft">>}, stored(<<"d">>)),
    ?assertMatch(#{<<"state">> := <<"published">>}, stored(<<"p">>)),
    ?assertMatch(#{<<"state">> := <<"archived">>, <<"previousState">> := <<"published">>},
        stored(<<"a">>)).

export_is_not_truncated(_) ->
    #{id := Id} = Ana = mfw_test:user(<<"ana">>),
    ok = mfw_db:insert_missing(<<"history">>,
        [{integer_to_binary(N), #{<<"userId">> => Id}} || N <- lists:seq(1, 5001)]),
    {200, #{<<"history">> := History}} = mfw_test:get(Ana, "/me/export"),
    ?assertEqual(5001, length(History)).

purge_erases_blocked_books(_) ->
    #{id := Id} = Ana = mfw_test:user(<<"ana">>),
    ok = book(Id, <<"b">>, #{<<"state">> => <<"blocked">>, <<"blockedFrom">> => <<"published">>}),
    {200, _} = mfw_test:post(Ana, "/me/deletion", #{}),
    {ok, _} = mfw_users:set(Id, #{<<"deleteAt">> => mfw_clock:now() - 1}),
    ok = mfw_privacy:purge(),
    ?assertMatch(#{<<"state">> := <<"purging">>}, stored(<<"b">>)),
    ok = mfw_lifecycle:purge(),
    ?assertMatch(#{<<"state">> := <<"purged">>}, stored(<<"b">>)),
    ?assertNot(is_map_key(<<"title">>, stored(<<"b">>))).

failing_item_does_not_stop_purge(_) ->
    #{id := Ana} = mfw_test:user(<<"ana">>),
    #{id := Bia} = mfw_test:user(<<"bia">>),
    Due = mfw_clock:now() - 10,
    {ok, _} = mfw_users:set(Ana, #{<<"deleteAt">> => Due, <<"avatar">> => 1}),
    {ok, _} = mfw_users:set(Bia, #{<<"deleteAt">> => Due + 1}),
    ok = mfw_privacy:purge(),
    ?assertMatch(#{<<"status">> := <<"deleted">>}, mfw_users:get(Bia)),
    ok = book(Ana, <<"x">>, #{<<"state">> => <<"purging">>, <<"cover">> => 1}),
    ok = book(Ana, <<"y">>, #{<<"state">> => <<"purging">>}),
    ok = mfw_lifecycle:purge(),
    ?assertMatch(#{<<"state">> := <<"purged">>}, stored(<<"y">>)),
    ok = mfw_db:insert(<<"uploads">>, #{<<"_id">> => 1, <<"createdAt">> => 1}),
    ok = mfw_db:insert(<<"uploads">>, #{<<"_id">> => <<"ok">>, <<"createdAt">> => 2}),
    ok = mfw_uploads:purge(),
    ?assertEqual(0, mfw_db:count(<<"uploads">>, #{<<"_id">> => <<"ok">>})).

repeated_request_schedules_books(_) ->
    #{id := Id} = Ana = mfw_test:user(<<"ana">>),
    {200, _} = mfw_test:post(Ana, "/me/deletion", #{}),
    ok = book(Id, <<"d">>, #{<<"state">> => <<"draft">>}),
    {200, _} = mfw_test:post(Ana, "/me/deletion", #{}),
    ?assertMatch(#{<<"state">> := <<"deleted">>}, stored(<<"d">>)).

book(Author, Id, Fields) ->
    mfw_db:insert(<<"books">>, Fields#{<<"_id">> => Id, <<"slug">> => Id,
        <<"authorId">> => Author, <<"title">> => Id, <<"chapterOrder">> => []}).

stored(Id) ->
    mfw_db:find_one(<<"books">>, #{<<"_id">> => Id}).
