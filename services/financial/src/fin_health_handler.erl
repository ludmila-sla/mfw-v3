-module(fin_health_handler).

-export([init/2]).

-spec init(cowboy_req:req(), health | ready) -> {ok, cowboy_req:req(), health | ready}.
init(Req, Check) ->
    {Status, Body} = check(Check),
    Reply = cowboy_req:reply(Status, #{<<"content-type">> => <<"application/json">>},
        json:encode(Body), Req),
    {ok, Reply, Check}.

check(health) ->
    {200, #{status => <<"ok">>}};
check(ready) ->
    Dependencies = #{
        postgres => fin_db:status(),
        rabbitmq => fin_dependency:status(fin_broker),
        consumer => fin_consumer:status()
    },
    case lists:all(fun(Status) -> Status =:= up end, maps:values(Dependencies)) of
        true -> {200, Dependencies#{status => <<"ready">>}};
        false -> {503, Dependencies#{status => <<"unavailable">>}}
    end.
