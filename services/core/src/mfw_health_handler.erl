-module(mfw_health_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(health, _Request, _Session) ->
    case mfw_health:check() of
        ok ->
            {ok, #{status => ok}};
        {error, Down} ->
            logger:warning(#{event => unhealthy, dependencies => Down}),
            {error, internal, 503}
    end.
