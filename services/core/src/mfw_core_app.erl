-module(mfw_core_app).

-behaviour(application).

-export([start/2, stop/1]).

-spec start(application:start_type(), term()) -> {ok, pid()} | {error, term()}.
start(_Type, _Args) ->
    ok = logger:update_handler_config(default, formatter, {mfw_log_formatter, #{}}),
    ok = logger:set_application_level(mfw_core, info),
    Config = mfw_config:load(),
    ok = persistent_term:put(mfw_config, Config),
    ok = mfw_google:reset(),
    ok = mfw_db:reset(),
    case mfw_core_sup:start_link(Config) of
        {ok, Pid} -> {ok, Pid};
        {error, Reason} -> {error, Reason}
    end.

-spec stop(term()) -> ok.
stop(_State) ->
    ok.
