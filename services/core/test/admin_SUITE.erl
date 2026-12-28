-module(admin_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, init_per_testcase/2, end_per_testcase/2]).
-export([roles_required/1, users/1, categories/1, moderation/1, books/1, settings/1]).

all() -> [roles_required, users, categories, moderation, books, settings].

init_per_testcase(_Case, Config) ->
    ok = mfw_test:start(),
    Config.

end_per_testcase(_Case, _Config) ->
    mfw_test:stop().

roles_required(_Config) ->
    Ana = mfw_test:user(<<"ana">>),
    Mod = staff(<<"modera">>, <<"moderator">>),
    Routes = [{Path, Method, Access}
        || {"/v1/admin" ++ _ = Path, _, Methods} <- mfw_router:routes(),
            Method := {_, Access} <- Methods],
    ?assertEqual(19, length(Routes)),
    lists:foreach(fun({"/v1" ++ Path, Method, {role, Roles}}) ->
        Verb = binary_to_existing_atom(string:lowercase(Method)),
        Body = case Verb of get -> none; delete -> none; _ -> #{} end,
        ?assertMatch({401, _}, mfw_test:request(Verb, anonymous, Path, Body)),
        ?assertMatch({403, _}, mfw_test:request(Verb, Ana, Path, Body)),
        lists:member(<<"moderator">>, Roles) orelse
            ?assertMatch({403, _}, mfw_test:request(Verb, Mod, Path, Body))
    end, Routes),
    ?assertEqual(1, mfw_db:count(<<"audit">>, #{})).

settings(_Config) ->
    Root = staff(<<"root">>, <<"admin">>),
    Mod = staff(<<"modera">>, <<"moderator">>),
    Values = #{reading_heartbeat_seconds => 20, reading_idle_seconds => 90,
        reading_daily_limit_seconds => 7200, ad_every_chapters => 5},
    ?assertMatch({200, #{<<"reading_heartbeat_seconds">> := 30, <<"ad_every_chapters">> := 3}},
        mfw_test:get(Root, "/admin/settings")),
    ?assertMatch({403, _}, mfw_test:put(Mod, "/admin/settings", Values)),
    ?assertMatch({400, _}, mfw_test:put(Root, "/admin/settings",
        Values#{reading_heartbeat_seconds => 1})),
    ?assertMatch({400, _}, mfw_test:put(Root, "/admin/settings", #{})),
    ?assertEqual(0, mfw_db:count(<<"audit">>, #{<<"action">> => <<"settings.changed">>})),
    ?assertMatch({200, #{<<"reading_heartbeat_seconds">> := 20}},
        mfw_test:put(Root, "/admin/settings", Values)),
    ?assertEqual(20, mfw_settings:get(reading_heartbeat_seconds)),
    ?assertEqual(1, mfw_db:count(<<"audit">>, #{<<"action">> => <<"settings.changed">>,
        <<"data.before.reading_heartbeat_seconds">> => 30})),
    ?assertMatch({200, #{<<"accounts">> := 2, <<"openReports">> := 0, <<"readers30d">> := 0}},
        mfw_test:get(Root, "/admin/indicators")),
    ?assertMatch({403, _}, mfw_test:get(Mod, "/admin/indicators")).

users(_Config) ->
    Root = staff(<<"root">>, <<"admin">>),
    Mod = staff(<<"modera">>, <<"moderator">>),
    Ana = mfw_test:user(<<"ana">>),
    Reason = #{reason => <<"abuso">>},
    ?assertMatch({403, _}, mfw_test:put(Mod, "/admin/users/root/suspension", Reason)),
    ?assertMatch({403, _}, mfw_test:put(Root, "/admin/users/root/suspension", Reason)),
    {204, _} = mfw_test:put(Mod, "/admin/users/ana/suspension", Reason),
    ?assertMatch({403, _}, mfw_test:get(Ana, "/me/books")),
    ?assertMatch({200, #{<<"suspended">> := true}}, mfw_test:get(Ana, "/me")),
    {204, _} = mfw_test:delete(Mod, "/admin/users/ana/suspension"),
    ?assertMatch({200, _}, mfw_test:get(Ana, "/me/books")),
    {204, _} = mfw_test:put(Root, "/admin/users/ana/roles/moderator", #{}),
    ?assertMatch({200, _}, mfw_test:get(Ana, "/admin/reports")),
    {204, _} = mfw_test:delete(Root, "/admin/users/ana/roles/moderator"),
    ?assertMatch({403, _}, mfw_test:get(Ana, "/admin/reports")),
    ?assertMatch({404, _}, mfw_test:put(Root, "/admin/users/ana/roles/dono", #{})),
    ?assertMatch({403, _}, mfw_test:delete(Root, "/admin/users/root/roles/admin")),
    {200, #{<<"items">> := [#{<<"username">> := <<"ana">>} = Listed]}} =
        mfw_test:get(Root, "/admin/users?q=an"),
    ?assertNot(is_map_key(<<"email">>, Listed)),
    ?assertEqual([<<"role.granted">>, <<"role.granted">>, <<"role.granted">>,
        <<"role.revoked">>, <<"user.reinstated">>, <<"user.suspended">>], actions(Root)).

categories(_Config) ->
    Root = staff(<<"root">>, <<"admin">>),
    {201, _} = mfw_test:post(Root, "/admin/categories", #{name => <<"Humor">>}),
    ?assertMatch({409, _}, mfw_test:post(Root, "/admin/categories", #{name => <<"humor">>})),
    {200, #{<<"items">> := Items}} = mfw_test:get(anonymous, "/categories"),
    ?assertEqual(<<"Humor">>, lists:last(Items)),
    ?assertEqual(11, length(Items)),
    {201, _} = mfw_test:post(Root, "/me/books", book(<<"Riso">>, <<"Humor">>)),
    ?assertMatch({409, _}, mfw_test:delete(Root, "/admin/categories/Humor")),
    {204, _} = mfw_test:delete(Root, "/admin/categories/Terror"),
    ?assertMatch({404, _}, mfw_test:delete(Root, "/admin/categories/Terror")),
    ?assertMatch({400, _}, mfw_test:post(Root, "/me/books", book(<<"Medo">>, <<"Terror">>))),
    ?assertEqual([<<"category.created">>, <<"category.removed">>, <<"role.granted">>],
        actions(Root)).

moderation(_Config) ->
    Root = staff(<<"root">>, <<"admin">>),
    {Ana, Bia} = {mfw_test:user(<<"ana">>), mfw_test:user(<<"bia">>)},
    Slug = published(Ana, <<"Obra">>),
    {201, _} = mfw_test:post(Bia, "/reports", report(<<"book">>, Slug)),
    {201, _} = mfw_test:post(Bia, "/reports", report(<<"profile">>, <<"ana">>)),
    {200, #{<<"items">> := [#{<<"id">> := Book, <<"bookSlug">> := Slug, <<"owner">> := <<"ana">>},
        #{<<"id">> := Profile}]}} = mfw_test:get(Root, "/admin/reports"),
    Decide = fun(Id, Decision) ->
        mfw_test:post(Root, ["/admin/reports/", Id, "/decision"],
            #{decision => Decision, note => <<"analisado">>})
    end,
    ?assertMatch({400, _}, Decide(Profile, <<"remove_content">>)),
    {204, _} = Decide(Profile, <<"dismiss">>),
    ?assertMatch({409, _}, Decide(Profile, <<"dismiss">>)),
    {204, _} = Decide(Book, <<"remove_content">>),
    ?assertMatch({404, _}, mfw_test:get(anonymous, ["/books/", Slug])),
    ?assertMatch({200, #{<<"items">> := []}}, mfw_test:get(Root, "/admin/reports")),
    ?assertEqual([<<"book.blocked">>, <<"report.resolved">>, <<"report.resolved">>,
        <<"role.granted">>], actions(Root)).

books(_Config) ->
    Root = staff(<<"root">>, <<"admin">>),
    Ana = mfw_test:user(<<"ana">>),
    Slug = published(Ana, <<"Obra">>),
    Block = ["/admin/books/", Slug, "/block"],
    {204, _} = mfw_test:put(Root, Block, #{reason => <<"plagio">>}),
    ?assertMatch({409, _}, mfw_test:put(Root, Block, #{reason => <<"plagio">>})),
    ?assertMatch({200, #{<<"state">> := <<"blocked">>}}, mfw_test:get(Ana, ["/me/books/", Slug])),
    ?assertMatch({409, _}, mfw_test:post(Ana, ["/me/books/", Slug, "/publish"], #{})),
    ?assertMatch({409, _}, mfw_test:put(Ana, ["/me/books/", Slug, "/archive"], #{})),
    ?assertMatch({409, _}, mfw_test:put(Ana, ["/me/books/", Slug, "/deletion"], #{})),
    {204, _} = mfw_test:delete(Root, Block),
    ?assertMatch({200, _}, mfw_test:get(anonymous, ["/books/", Slug])),
    {204, _} = mfw_test:put(Root, ["/admin/books/", Slug, "/age"],
        #{age => <<"16+">>, reason => <<"violencia">>}),
    {200, #{<<"age">> := <<"16+">>, <<"version">> := Version}} =
        mfw_test:get(Ana, ["/me/books/", Slug]),
    Update = (book(<<"Obra">>, <<"Drama">>))#{version => Version},
    ?assertMatch({400, #{<<"fields">> := #{<<"age">> := _}}},
        mfw_test:put(Ana, ["/me/books/", Slug], Update)),
    ?assertMatch({200, _}, mfw_test:put(Ana, ["/me/books/", Slug], Update#{age => <<"16+">>})),
    ?assertEqual([<<"book.age_revised">>, <<"book.blocked">>, <<"book.unblocked">>,
        <<"role.granted">>], actions(Root)).

staff(Username, Role) ->
    User = mfw_test:user(Username),
    ok = mfw_admin:grant(Username, Role),
    User.

actions(Root) ->
    {200, #{<<"items">> := Items}} = mfw_test:get(Root, "/admin/audit?limit=100"),
    lists:sort([Action || #{<<"action">> := Action} <- Items]).

report(Type, Target) ->
    #{targetType => Type, targetId => Target, reason => <<"other">>}.

book(Title, Category) ->
    #{title => Title, synopsis => <<"s">>, category => Category, tags => [], age => <<"Livre">>,
        warnings => []}.

published(Author, Title) ->
    {201, #{<<"slug">> := Slug}} = mfw_test:post(Author, "/me/books", book(Title, <<"Drama">>)),
    Base = ["/me/books/", Slug, "/chapters"],
    {201, #{<<"id">> := Chapter}} = mfw_test:post(Author, Base, #{title => <<"Um">>}),
    {200, _} = mfw_test:put(Author, [Base, "/", Chapter], #{title => <<"Um">>,
        blocks => [#{id => <<"p1">>, text => <<"Texto">>}], version => 0}),
    {200, _} = mfw_test:put(Author, [Base, "/", Chapter, "/publication"], #{}),
    {200, _} = mfw_test:post(Author, ["/me/books/", Slug, "/publish"], #{}),
    Slug.
