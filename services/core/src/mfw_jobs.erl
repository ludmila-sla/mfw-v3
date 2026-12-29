-module(mfw_jobs).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").

-export([start_link/1, run/0, each/2]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

-spec start_link(pos_integer()) -> gen_server:start_ret().
start_link(Interval) ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, Interval, []).

-spec run() -> ok.
run() ->
    lists:foreach(fun run_job/1, jobs()).

-spec each(fun((Item) -> term()), [Item]) -> ok.
each(Fun, Items) ->
    lists:foreach(fun(Item) ->
        try
            Fun(Item)
        catch
            Class:Reason ->
                ?LOG_ERROR(#{event => job_item_failed, class => Class, reason => Reason})
        end
    end, Items).

jobs() ->
    [{purge_accounts, fun mfw_privacy:purge/0}, {purge_books, fun mfw_lifecycle:purge/0}, {purge_outbox, fun mfw_outbox:purge/0},
        {purge_evidence, fun mfw_cases:purge/0}, {purge_bans, fun mfw_bans:purge/0},
        {purge_uploads, fun mfw_uploads:purge/0}].

run_job({Name, Job}) ->
    try
        ok = Job()
    catch
        Class:Reason ->
            ?LOG_ERROR(#{event => job_failed, job => Name, class => Class, reason => Reason})
    end.

-spec init(pos_integer()) -> {ok, pos_integer()}.
init(Interval) ->
    schedule(Interval),
    {ok, Interval}.

-spec handle_call(term(), gen_server:from(), pos_integer()) -> {reply, ignored, pos_integer()}.
handle_call(_, _, Interval) ->
    {reply, ignored, Interval}.

-spec handle_cast(term(), pos_integer()) -> {noreply, pos_integer()}.
handle_cast(_, Interval) ->
    {noreply, Interval}.

-spec handle_info(term(), pos_integer()) -> {noreply, pos_integer()}.
handle_info(run, Interval) ->
    ok = run(),
    schedule(Interval),
    {noreply, Interval};
handle_info(_, Interval) ->
    {noreply, Interval}.

schedule(Interval) ->
    _ = erlang:send_after(Interval, self(), run),
    ok.
