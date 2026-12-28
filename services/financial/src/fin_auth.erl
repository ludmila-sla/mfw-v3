-module(fin_auth).

-export([account/1]).

-define(TIMEOUT_MS, 2000).

-spec account(binary() | undefined) -> {ok, map()} | {error, unauthenticated | unavailable}.
account(<<"Bearer ", _/binary>> = Authorization) ->
    Authenticate = application:get_env(mfw_financial, authenticator, fun core/1),
    Authenticate(Authorization);
account(_) ->
    {error, unauthenticated}.

core(Authorization) ->
    #{core_url := Url} = persistent_term:get(fin_config),
    Request = {Url ++ "/me", [{"authorization", binary_to_list(Authorization)}]},
    case httpc:request(get, Request, [{timeout, ?TIMEOUT_MS}, {autoredirect, false}],
            [{body_format, binary}]) of
        {ok, {{_, 200, _}, _, Body}} -> {ok, json:decode(Body)};
        {ok, {{_, 401, _}, _, _}} -> {error, unauthenticated};
        _ -> {error, unavailable}
    end.
