-module(mfw_categories).

-export([all/0, defaults/0, add/1, remove/1]).

-define(COLLECTION, <<"categories">>).

-spec all() -> [binary()].
all() ->
    case stored() of
        [] -> defaults();
        Names -> Names
    end.

-spec add(binary()) -> ok.
add(Name) ->
    ok = seed(),
    Wanted = mfw_search:normalize(Name),
    lists:any(fun(Existing) -> mfw_search:normalize(Existing) =:= Wanted end, stored())
        andalso mfw_reply:stop(conflict),
    case mfw_db:insert(?COLLECTION, #{<<"_id">> => Name, <<"position">> => mfw_clock:now()}) of
        ok -> ok;
        duplicate -> mfw_reply:stop(conflict)
    end.

-spec remove(binary()) -> ok.
remove(Name) ->
    ok = seed(),
    Names = stored(),
    lists:member(Name, Names) orelse mfw_reply:stop(not_found),
    InUse = mfw_db:count(<<"books">>,
        #{<<"category">> => Name, <<"state">> => #{<<"$ne">> => <<"purged">>}}),
    InUse =:= 0 andalso length(Names) > 1 orelse mfw_reply:stop(conflict),
    1 = mfw_db:delete(?COLLECTION, #{<<"_id">> => Name}),
    ok.

stored() ->
    [Name || #{<<"_id">> := Name} <- mfw_db:find(?COLLECTION, #{},
        #{sort => {<<"position">>, 1, <<"_id">>, 1}})].

seed() ->
    lists:foreach(fun({Position, Name}) ->
        _ = mfw_db:insert(?COLLECTION, #{<<"_id">> => Name, <<"position">> => Position})
    end, case stored() of
        [] -> lists:enumerate(0, defaults());
        _ -> []
    end).

-spec defaults() -> [binary()].
defaults() ->
    [<<"Fantasia">>, <<"Ficção científica"/utf8>>, <<"Romance">>, <<"Suspense">>, <<"Terror">>,
        <<"Contos">>, <<"Poesia">>, <<"Drama">>, <<"Aventura">>, <<"Não ficção"/utf8>>].
