-module(fin_fund).

-export([close/2, release/1, periods/0, earnings/1, split/2]).

-define(ZONE, "'America/Sao_Paulo'").
-define(IN_MONTH(Column), "to_char(" Column " AT TIME ZONE " ?ZONE ", 'YYYY-MM') = $1").

-spec close(binary(), term()) ->
    {ok, map()} | {error, validation_failed | conflict | unavailable}.
close(Month, AdRevenue) when is_integer(AdRevenue), AdRevenue >= 0 ->
    #{fund_subscription_bps := SubscriptionShare, fund_ad_bps := AdShare} =
        persistent_term:get(fin_config),
    case {valid(Month), SubscriptionShare, AdShare} of
        {false, _, _} ->
            {error, validation_failed};
        {_, undefined, _} ->
            {error, unavailable};
        {_, _, undefined} ->
            {error, unavailable};
        _ ->
            guarded(fun(Connection) ->
                close(Connection, Month, AdRevenue, {SubscriptionShare, AdShare})
            end)
    end;
close(_, _) ->
    {error, validation_failed}.

-spec release(binary()) -> ok | {error, not_found}.
release(Month) ->
    guarded(fun(Connection) ->
        case fin_db:query(Connection,
                "SELECT released_at IS NOT NULL FROM periods WHERE month = $1 FOR UPDATE",
                [Month]) of
            {0, []} ->
                throw({fund, not_found});
            {1, [{true}]} ->
                ok;
            {1, [{false}]} ->
                {_, Rows} = fin_db:query(Connection,
                    "SELECT author_id, amount_cents FROM earnings "
                    "WHERE month = $1 AND amount_cents > 0", [Month]),
                lists:foreach(fun({Author, Amount}) ->
                    posted = fin_ledger:post(Connection,
                        <<"release:", Month/binary, ":", Author/binary>>, <<"release">>,
                        [{<<"pending:", Author/binary>>, -Amount},
                            {<<"author:", Author/binary>>, Amount}])
                end, Rows),
                {1, _} = fin_db:query(Connection,
                    "UPDATE periods SET released_at = now() WHERE month = $1", [Month]),
                ok
        end
    end).

-spec periods() -> [map()].
periods() ->
    fin_db:transaction(fun(Connection) ->
        {_, Rows} = fin_db:query(Connection,
            "SELECT month, ad_revenue_cents, subscription_revenue_cents, fund_cents, "
            "total_milliseconds, released_at IS NOT NULL FROM periods ORDER BY month DESC", []),
        [period(Row) || Row <- Rows]
    end).

-spec earnings(binary()) -> map().
earnings(Author) ->
    fin_db:transaction(fun(Connection) ->
        {_, Rows} = fin_db:query(Connection,
            "SELECT e.month, e.milliseconds, e.amount_cents, p.released_at IS NOT NULL "
            "FROM earnings e JOIN periods p ON p.month = e.month "
            "WHERE e.author_id = $1 ORDER BY e.month DESC", [Author]),
        #{
            pendingCents => fin_ledger:balance(Connection, <<"pending:", Author/binary>>),
            availableCents => fin_ledger:balance(Connection, <<"author:", Author/binary>>),
            periods => [#{month => Month, milliseconds => Time, amountCents => Amount,
                released => Released} || {Month, Time, Amount, Released} <- Rows]
        }
    end).

-spec split(non_neg_integer(), [{binary(), pos_integer()}]) -> [{binary(), non_neg_integer()}].
split(_, []) ->
    [];
split(Fund, Times) ->
    Total = lists:sum([Time || {_, Time} <- Times]),
    Shares = [{Author, Fund * Time div Total, Fund * Time rem Total} || {Author, Time} <- Times],
    Left = Fund - lists:sum([Base || {_, Base, _} <- Shares]),
    Ranked = lists:sort(fun({A, _, RestA}, {B, _, RestB}) ->
        {-RestA, A} =< {-RestB, B}
    end, Shares),
    {Extra, Others} = lists:split(Left, Ranked),
    lists:sort([{Author, Base + 1} || {Author, Base, _} <- Extra]
        ++ [{Author, Base} || {Author, Base, _} <- Others]).

guarded(Fun) ->
    try
        fin_db:transaction(Fun)
    catch
        throw:{fund, Reason} -> {error, Reason}
    end.

valid(Month) ->
    case re:run(Month, "^[0-9]{4}-(0[1-9]|1[0-2])$", [{capture, none}]) of
        match -> Month < current_month();
        nomatch -> false
    end.

current_month() ->
    Clock = application:get_env(mfw_financial, clock,
        fun() -> erlang:system_time(second) end),
    {{Year, Month, _}, _} = calendar:system_time_to_universal_time(Clock() - 3 * 3600, second),
    iolist_to_binary(io_lib:format("~4..0b-~2..0b", [Year, Month])).

close(Connection, Month, AdRevenue, {SubscriptionShare, AdShare}) ->
    _ = fin_db:query(Connection, "SELECT pg_advisory_xact_lock(hashtextextended($1, 1))",
        [Month]),
    case stored(Connection, Month) of
        #{adRevenueCents := AdRevenue} = Period ->
            {ok, Period};
        #{} ->
            throw({fund, conflict});
        none ->
            {1, [{Net}]} = fin_db:query(Connection,
                "SELECT COALESCE(sum(e.amount_cents), 0)::bigint FROM ledger_entries e "
                "JOIN ledger_transactions t ON t.id = e.transaction_id "
                "WHERE e.account = 'revenue:subscriptions' "
                "AND t.kind IN ('subscription', 'reversal') AND " ?IN_MONTH("t.created_at"),
                [Month]),
            {_, Times} = fin_db:query(Connection,
                "SELECT author_id, sum(milliseconds)::bigint FROM reading_credits WHERE "
                ?IN_MONTH("occurred_at") " GROUP BY author_id", [Month]),
            FromSubscriptions = max(Net, 0) * SubscriptionShare div 10000,
            FromAds = AdRevenue * AdShare div 10000,
            Fund = FromSubscriptions + FromAds,
            Total = lists:sum([Time || {_, Time} <- Times]),
            {1, _} = fin_db:query(Connection,
                "INSERT INTO periods (month, ad_revenue_cents, subscription_revenue_cents, "
                "fund_cents, total_milliseconds) VALUES ($1, $2, $3, $4, $5)",
                [Month, AdRevenue, Net, Fund, Total]),
            Shares = split(Fund, Times),
            lists:foreach(fun({Author, Amount}) ->
                {Author, Time} = lists:keyfind(Author, 1, Times),
                {1, _} = fin_db:query(Connection,
                    "INSERT INTO earnings (month, author_id, milliseconds, amount_cents) "
                    "VALUES ($1, $2, $3, $4)", [Month, Author, Time, Amount])
            end, Shares),
            ok = record_ads(Connection, Month, AdRevenue),
            ok = allocate(Connection, Month, Shares, FromSubscriptions, FromAds),
            {ok, stored(Connection, Month)}
    end.

record_ads(_, _, 0) ->
    ok;
record_ads(Connection, Month, AdRevenue) ->
    posted = fin_ledger:post(Connection, <<"ads:", Month/binary>>, <<"ads">>,
        [{<<"cash">>, -AdRevenue}, {<<"revenue:ads">>, AdRevenue}]),
    ok.

allocate(_, _, [], _, _) ->
    ok;
allocate(Connection, Month, Shares, FromSubscriptions, FromAds) ->
    Debits = [{<<"revenue:subscriptions">>, -FromSubscriptions}, {<<"revenue:ads">>, -FromAds}],
    Credits = [{<<"pending:", Author/binary>>, Amount} || {Author, Amount} <- Shares],
    case [Entry || {_, Amount} = Entry <- Debits ++ Credits, Amount =/= 0] of
        [] ->
            ok;
        Entries ->
            posted = fin_ledger:post(Connection, <<"fund:", Month/binary>>, <<"fund">>, Entries),
            ok
    end.

stored(Connection, Month) ->
    case fin_db:query(Connection,
            "SELECT month, ad_revenue_cents, subscription_revenue_cents, fund_cents, "
            "total_milliseconds, released_at IS NOT NULL FROM periods WHERE month = $1",
            [Month]) of
        {1, [Row]} -> period(Row);
        {0, []} -> none
    end.

period({Month, Ad, Subscriptions, Fund, Time, Released}) ->
    #{month => Month, adRevenueCents => Ad, subscriptionRevenueCents => Subscriptions,
        fundCents => Fund, milliseconds => Time, released => Released}.
