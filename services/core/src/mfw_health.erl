-module(mfw_health).

-export([check/0]).

-define(DEPENDENCIES, [mfw_mongo, mfw_redis]).

-spec check() -> ok | {error, [atom()]}.
check() ->
    case [Name || Name <- ?DEPENDENCIES, mfw_dependency:status(Name) =:= down] of
        [] -> ok;
        Down -> {error, Down}
    end.
