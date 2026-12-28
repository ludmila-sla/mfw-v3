-module(mfw_premium).

-export([handle/1, until/1]).

-spec handle(map()) -> ok.
handle(#{<<"type">> := <<"subscription.updated">>, <<"data">> := Data}) ->
    #{<<"userId">> := Id, <<"premiumUntil">> := Until, <<"version">> := Version} = Data,
    true = is_integer(Version),
    Set = #{<<"premiumVersion">> => Version},
    Update = case Until of
        null -> #{<<"$set">> => Set, <<"$unset">> => #{<<"premiumUntil">> => <<>>}};
        _ when is_integer(Until) -> #{<<"$set">> => Set#{<<"premiumUntil">> => Until}}
    end,
    _ = mfw_db:update(<<"users">>,
        #{<<"_id">> => Id, <<"premiumVersion">> => #{<<"$not">> => #{<<"$gte">> => Version}}},
        Update),
    ok;
handle(#{<<"type">> := _}) ->
    ok.

-spec until(map()) -> integer() | null.
until(#{<<"premiumUntil">> := Until}) ->
    case Until > mfw_clock:now_ms() of
        true -> Until;
        false -> null
    end;
until(_) ->
    null.
