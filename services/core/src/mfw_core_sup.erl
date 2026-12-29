-module(mfw_core_sup).

-behaviour(supervisor).

-export([start_link/1, init/1]).

-spec start_link(mfw_config:config()) -> supervisor:startlink_ret().
start_link(Config) ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, Config).

-spec init(mfw_config:config()) -> {ok, {supervisor:sup_flags(), [supervisor:child_spec()]}}.
init(Config) ->
    ok = mfw_metrics:table(),
    Children = [
        dependency(mfw_mongo, mfw_mongo:spec(Config)),
        dependency(mfw_redis, mfw_redis:spec(Config)),
        dependency(mfw_broker, mfw_broker:spec(Config)),
        #{id => mfw_relay, start => {mfw_relay, start_link, [Config]}},
        #{id => mfw_consumer, start => {mfw_consumer, start_link, [Config]}},
        #{id => mfw_jobs, start => {mfw_jobs, start_link, [maps:get(job_interval, Config)]}},
        http(Config)
    ],
    {ok, {#{strategy => one_for_one, intensity => 5, period => 10}, Children}}.

dependency(Name, Spec) ->
    #{id => Name, start => {mfw_dependency, start_link, [Name, Spec]}}.

http(#{http_ip := Ip, http_port := Port}) ->
    ranch:child_spec(
        mfw_http,
        ranch_tcp,
        #{socket_opts => [{ip, Ip}, {port, Port}]},
        cowboy_clear,
        #{env => #{dispatch => mfw_router:dispatch()}}
    ).
