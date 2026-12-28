-module(report_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([duplicate_report/1, attachments/1, targets/1]).

-define(PNG, <<16#89, "PNG\r\n", 16#1A, "\n", 0:256>>).

all() -> [duplicate_report, attachments, targets].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

duplicate_report(_Config) ->
    {_Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    Report = report(<<"profile">>, <<"ana">>, #{}),
    {201, #{<<"status">> := <<"open">>, <<"dueAt">> := _}} = mfw_test:post(Bia, "/reports", Report),
    ?assertMatch({409, _}, mfw_test:post(Bia, "/reports", Report)),
    [#{<<"createdAt">> := Created, <<"dueAt">> := Due,
        <<"evidence">> := #{<<"username">> := <<"ana">>}}] =
        mfw_db:find(<<"reports">>, #{}, #{}),
    ?assertEqual(5 * 86400, Due - Created).

attachments(_Config) ->
    {_Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    Caio = mfw_test:user(<<"caio">>),
    Html = <<"<script>alert(1)</script>">>,
    Good = upload(Bia, ?PNG),
    Bad = upload(Bia, Html),
    Foreign = upload(Caio, ?PNG),
    Send = fun(Ids) ->
        mfw_test:post(Bia, "/reports", report(<<"profile">>, <<"ana">>, #{attachments => Ids}))
    end,
    ?assertMatch({400, #{<<"fields">> := #{<<"uploadId">> := _}}}, Send([Good, Bad])),
    ?assertMatch({400, _}, Send([Foreign])),
    ?assertMatch({400, _}, Send([<<"a">>, <<"b">>, <<"c">>, <<"d">>])),
    ?assertEqual(0, mfw_db:count(<<"reports">>, #{})),
    ?assertMatch({201, _}, Send([upload(Bia, ?PNG)])),
    [#{<<"attachments">> := [<<"evidence/", _/binary>>]}] = mfw_db:find(<<"reports">>, #{}, #{}).

targets(_Config) ->
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Ana, "/me/books",
        #{title => <<"Obra">>, synopsis => <<"S">>, category => <<"Fantasia">>, tags => [],
            age => <<"Livre">>, warnings => []}),
    Book = report(<<"book">>, Slug, #{}),
    ?assertMatch({404, _}, mfw_test:post(Bia, "/reports", Book)),
    ?assertMatch({404, _}, mfw_test:post(Bia, "/reports", report(<<"comment">>, <<"nada">>, #{}))),
    ?assertMatch({403, _},
        mfw_test:post(Ana, "/reports", report(<<"profile">>, <<"ana">>, #{}))),
    ?assertMatch({401, _},
        mfw_test:post(anonymous, "/reports", report(<<"profile">>, <<"ana">>, #{}))),
    ?assertMatch({400, _},
        mfw_test:post(Bia, "/reports", report(<<"profile">>, <<"ana">>, #{reason => <<"x">>}))).

report(Type, Target, Extra) ->
    maps:merge(#{targetType => Type, targetId => Target, reason => <<"spam">>}, Extra).

upload(Who, Body) ->
    {201, #{<<"uploadId">> := Id, <<"url">> := Url}} = mfw_test:post(Who, "/me/uploads",
        #{kind => <<"evidence">>, contentType => <<"image/png">>, size => byte_size(Body)}),
    {ok, {{_, 200, _}, _, _}} =
        httpc:request(put, {binary_to_list(Url), [], "image/png", Body}, [], []),
    Id.
