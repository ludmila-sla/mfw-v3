-module(mfw_settings).

-export([get/1, all/0, change/2]).

-define(COLLECTION, <<"settings">>).
-define(ID, <<"platform">>).

-type name() :: reading_heartbeat_seconds | reading_idle_seconds
    | reading_daily_limit_seconds | ad_every_chapters.

-export_type([name/0]).

-spec get(name()) -> pos_integer().
get(Name) ->
    maps:get(Name, all()).

-spec all() -> #{name() => pos_integer()}.
all() ->
    Stored = case mfw_db:find_one(?COLLECTION, #{<<"_id">> => ?ID}) of
        undefined -> #{};
        Doc -> Doc
    end,
    Config = persistent_term:get(mfw_config),
    maps:from_list([{Name, maps:get(atom_to_binary(Name), Stored, maps:get(Name, Config))}
        || Name <- names()]).

-spec change(map(), map()) -> ok.
change(#{<<"_id">> := Actor}, Input) ->
    Before = all(),
    Values = maps:from_list([{Name, maps:get(atom_to_binary(Name), Input)} || Name <- names()]),
    _ = mfw_db:upsert(?COLLECTION, #{<<"_id">> => ?ID}, #{<<"$set">> => Input}),
    mfw_audit:record(Actor, <<"settings.changed">>, #{before => Before, 'after' => Values}).

names() ->
    [reading_heartbeat_seconds, reading_idle_seconds, reading_daily_limit_seconds,
        ad_every_chapters].
