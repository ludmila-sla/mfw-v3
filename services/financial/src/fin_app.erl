-module(fin_app).

-behaviour(application).

-export([start/2, stop/1]).

-spec start(application:start_type(), term()) -> {ok, pid()} | {error, term()}.
start(_Type, _Args) ->
    ok = logger:update_handler_config(default, formatter, {fin_log_formatter, #{}}),
    ok = logger:set_application_level(mfw_financial, info),
    Config = fin_config:load(),
    ok = persistent_term:put(fin_config, Config),
    case fin_sup:start_link(Config) of
        {ok, Pid} -> {ok, Pid};
        {error, Reason} -> {error, Reason}
    end.

-spec stop(term()) -> ok.
stop(_State) ->
    ok.
