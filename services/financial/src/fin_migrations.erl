-module(fin_migrations).

-export([run/0]).

-define(LOCK, 727001).

-spec run() -> [binary()].
run() ->
    Directory = filename:join(code:priv_dir(mfw_financial), "migrations"),
    Files = lists:sort(filelib:wildcard("*.sql", Directory)),
    fin_db:transaction(fun(Connection) ->
        _ = fin_db:query(Connection, "SELECT pg_advisory_xact_lock($1)", [?LOCK]),
        ok = fin_db:script(Connection,
            "CREATE TABLE IF NOT EXISTS schema_migrations ("
            "version text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())"),
        {_, Rows} = fin_db:query(Connection, "SELECT version FROM schema_migrations", []),
        Applied = [Version || {Version} <- Rows],
        Pending = [File || File <- Files, not lists:member(list_to_binary(File), Applied)],
        [apply_file(Connection, Directory, File) || File <- Pending]
    end).

apply_file(Connection, Directory, File) ->
    {ok, Sql} = file:read_file(filename:join(Directory, File)),
    ok = fin_db:script(Connection, Sql),
    Version = list_to_binary(File),
    {1, _} = fin_db:query(Connection,
        "INSERT INTO schema_migrations (version) VALUES ($1)", [Version]),
    Version.
