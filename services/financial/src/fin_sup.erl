-module(fin_sup).

-behaviour(supervisor).

-export([start_link/1, init/1]).

-spec start_link(fin_config:config()) -> supervisor:startlink_ret().
start_link(Config) ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, Config).

-spec init(fin_config:config()) -> {ok, {supervisor:sup_flags(), [supervisor:child_spec()]}}.
init(#{http_ip := Ip, http_port := Port} = Config) ->
    ok = fin_metrics:table(),
    Dispatch = cowboy_router:compile([{'_', [
        {"/health", fin_health_handler, health},
        {"/ready", fin_health_handler, ready},
        {"/metrics", fin_metrics, metrics},
        {"/v1/subscription", fin_api_handler, subscription},
        {"/v1/webhooks/payments", fin_api_handler, webhook},
        {"/v1/earnings", fin_api_handler, earnings},
        {"/v1/export", fin_api_handler, data_export},
        {"/v1/withdrawals", fin_api_handler, withdrawals},
        {"/v1/admin/periods", fin_api_handler, periods},
        {"/v1/admin/periods/:month/close", fin_api_handler, close},
        {"/v1/admin/periods/:month/release", fin_api_handler, release}
    ]}]),
    Children = [
        #{id => fin_broker,
            start => {fin_dependency, start_link, [fin_broker, fin_broker:spec(Config)]}},
        #{id => fin_consumer, start => {fin_consumer, start_link, [Config]}},
        #{id => fin_relay, start => {fin_relay, start_link, [Config]}},
        ranch:child_spec(fin_http, ranch_tcp,
            #{socket_opts => [{ip, Ip}, {port, Port}]},
            cowboy_clear, #{env => #{dispatch => Dispatch}})
    ],
    {ok, {#{strategy => one_for_one, intensity => 5, period => 10}, Children}}.
