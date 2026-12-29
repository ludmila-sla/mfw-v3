-module(profile_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([edit_profile/1, avatar_upload/1, invalid_uploads/1, abandoned_uploads/1]).

-define(PNG, <<16#89, "PNG\r\n", 16#1A, "\n", 0:256>>).

all() -> [edit_profile, avatar_upload, invalid_uploads, abandoned_uploads].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

edit_profile(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    Pending = mfw_test:user(<<"caio">>, #{<<"status">> => <<"pending">>}),
    Change = #{name => <<"Ana Maria">>, bio => <<"Escrevo.">>},
    ?assertMatch({200, #{<<"bio">> := <<"Escrevo.">>}},
        mfw_test:put(Ana, "/authors/ana/profile", Change)),
    ?assertMatch({403, _}, mfw_test:put(Bia, "/authors/ana/profile", Change)),
    ?assertMatch({401, _}, mfw_test:put(anonymous, "/authors/ana/profile", Change)),
    ?assertMatch({403, _}, mfw_test:put(Pending, "/authors/caio/profile", Change)),
    ?assertMatch({400, #{<<"fields">> := #{<<"name">> := _}}},
        mfw_test:put(Ana, "/authors/ana/profile", #{name => <<" ">>, bio => <<>>})),
    ?assertMatch({200, #{<<"name">> := <<"Ana Maria">>, <<"avatarUrl">> := null}},
        mfw_test:get(anonymous, "/authors/ana")),
    ?assertMatch({404, _}, mfw_test:get(anonymous, "/authors/caio")).

upload(Who, Type, Body, DeclaredSize) ->
    {201, #{<<"uploadId">> := Id, <<"url">> := Url}} = mfw_test:post(Who, "/me/uploads",
        #{kind => <<"avatar">>, contentType => Type, size => DeclaredSize}),
    {ok, {{_, Status, _}, _, _}} = httpc:request(put,
        {binary_to_list(Url), [], binary_to_list(Type), Body}, [], []),
    {Id, Status}.

avatar_upload(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Bia = mfw_test:user(<<"bia">>),
    {Id, 200} = upload(Ana, <<"image/png">>, ?PNG, byte_size(?PNG)),
    ?assertMatch({400, #{<<"fields">> := #{<<"uploadId">> := _}}},
        mfw_test:put(Bia, "/me/avatar", #{uploadId => Id})),
    {200, #{<<"avatarUrl">> := Url}} = mfw_test:put(Ana, "/me/avatar", #{uploadId => Id}),
    {ok, {{_, 200, _}, _, Body}} =
        httpc:request(get, {binary_to_list(Url), []}, [], [{body_format, binary}]),
    ?assertEqual(?PNG, Body),
    ?assertMatch({400, _}, mfw_test:put(Ana, "/me/avatar", #{uploadId => Id})),
    ?assertMatch({204, _}, mfw_test:delete(Ana, "/me/avatar")),
    ?assertMatch({200, #{<<"avatarUrl">> := null}}, mfw_test:get(anonymous, "/authors/ana")),
    {ok, {{_, Gone, _}, _, _}} = httpc:request(get, {binary_to_list(Url), []}, [], []),
    ?assertEqual(404, Gone).

invalid_uploads(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    ?assertMatch({400, #{<<"fields">> := #{<<"contentType">> := _}}},
        mfw_test:post(Ana, "/me/uploads",
            #{kind => <<"avatar">>, contentType => <<"image/svg+xml">>, size => 10})),
    ?assertMatch({400, #{<<"fields">> := #{<<"size">> := _}}},
        mfw_test:post(Ana, "/me/uploads",
            #{kind => <<"avatar">>, contentType => <<"image/png">>, size => 6000000})),
    {_, Bigger} = upload(Ana, <<"image/png">>, ?PNG, byte_size(?PNG) - 1),
    ?assertEqual(403, Bigger),
    Html = <<"<script>alert(1)</script>">>,
    {Id, 200} = upload(Ana, <<"image/png">>, Html, byte_size(Html)),
    ?assertMatch({400, #{<<"fields">> := #{<<"uploadId">> := _}}},
        mfw_test:put(Ana, "/me/avatar", #{uploadId => Id})).

abandoned_uploads(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    {Old, 200} = upload(Ana, <<"image/png">>, ?PNG, byte_size(?PNG)),
    {Recent, 200} = upload(Ana, <<"image/png">>, ?PNG, byte_size(?PNG)),
    _ = mfw_db:update(<<"uploads">>, #{<<"_id">> => Old}, #{<<"$set">> => #{<<"createdAt">> => 0}}),
    ok = mfw_uploads:purge(),
    ?assertEqual(not_found, mfw_s3:get(<<"staging/", Old/binary>>)),
    ?assertEqual(undefined, mfw_db:find_one(<<"uploads">>, #{<<"_id">> => Old})),
    ?assertMatch({ok, _}, mfw_s3:get(<<"staging/", Recent/binary>>)),
    ?assertMatch({200, _}, mfw_test:put(Ana, "/me/avatar", #{uploadId => Recent})).
