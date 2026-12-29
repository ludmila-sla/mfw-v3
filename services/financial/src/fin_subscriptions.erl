-module(fin_subscriptions).

-export([status/1, start/1, cancel/1, apply_event/1]).

-include_lib("kernel/include/logger.hrl").

-define(MS(Column), "(extract(epoch FROM " Column ") * 1000)::bigint").

-spec status(binary()) -> map().
status(UserId) ->
    #{plan_price_cents := Price} = persistent_term:get(fin_config),
    fin_db:transaction(fun(Connection) ->
        Until = premium_until(Connection, UserId),
        Status = case {Until, latest(Connection, UserId)} of
            {null, _} -> <<"inactive">>;
            {_, {_, true}} -> <<"canceled">>;
            _ -> <<"active">>
        end,
        #{status => Status, premiumUntil => Until, priceCents => nullable(Price)}
    end).

-spec start(binary()) -> {ok, map()} | {error, conflict | unavailable}.
start(UserId) ->
    case persistent_term:get(fin_config) of
        #{payment_provider := Provider, plan_price_cents := Price}
                when Provider =/= undefined, Price =/= undefined ->
            case status(UserId) of
                #{status := <<"active">>} ->
                    {error, conflict};
                _ ->
                    Id = binary:encode_hex(crypto:strong_rand_bytes(16), lowercase),
                    {ok, Url} = Provider:checkout(Id, Price),
                    fin_db:transaction(fun(Connection) ->
                        {1, _} = fin_db:query(Connection,
                            "INSERT INTO subscriptions (id, user_id) VALUES ($1, $2)",
                            [Id, UserId]),
                        {ok, #{subscriptionId => Id, checkoutUrl => Url}}
                    end)
            end;
        _ ->
            {error, unavailable}
    end.

-spec cancel(binary()) -> ok | {error, not_found | unavailable}.
cancel(UserId) ->
    Subscriptions = fin_db:transaction(fun(Connection) ->
        {_, Rows} = fin_db:query(Connection,
            "SELECT id FROM subscriptions WHERE user_id = $1", [UserId]),
        [Id || {Id} <- Rows]
    end),
    case Subscriptions of
        [] ->
            {error, not_found};
        _ ->
            case lists:all(fun(Id) -> cancel_at_provider(Id) =:= ok end, Subscriptions) of
                true -> mark_canceled(Subscriptions);
                false -> {error, unavailable}
            end
    end.

cancel_at_provider(Subscription) ->
    case persistent_term:get(fin_config) of
        #{payment_provider := undefined} ->
            {error, unavailable};
        #{payment_provider := Provider} ->
            try
                ok = Provider:cancel(Subscription)
            catch
                Class:Reason ->
                    ?LOG_WARNING(#{event => provider_cancel_failed, class => Class,
                        reason => Reason}),
                    {error, unavailable}
            end
    end.

mark_canceled(Subscriptions) ->
    fin_db:transaction(fun(Connection) ->
        lists:foreach(fun(Id) ->
            {1, _} = fin_db:query(Connection,
                "UPDATE subscriptions SET canceled_at = COALESCE(canceled_at, now()) "
                "WHERE id = $1", [Id])
        end, Subscriptions)
    end).

-spec apply_event(map()) -> ok | duplicate | {error, invalid | not_found | unavailable}.
apply_event(#{<<"id">> := EventId, <<"type">> := Type,
        <<"data">> := #{<<"subscriptionId">> := Subscription} = Data})
        when is_binary(EventId), is_binary(Subscription) ->
    case valid(Type, Data) of
        true ->
            try
                Outcome = fin_db:transaction(fun(Connection) ->
                    once(Connection, EventId, Type, Subscription, Data)
                end),
                stop_renewal(Type, Subscription, Outcome)
            catch
                throw:{subscription, Reason} -> {error, Reason}
            end;
        false ->
            {error, invalid}
    end;
apply_event(_) ->
    {error, invalid}.

stop_renewal(<<"subscription.paid">>, Subscription, Outcome) ->
    Canceled = fin_db:transaction(fun(Connection) ->
        {_, Rows} = fin_db:query(Connection,
            "SELECT id FROM subscriptions WHERE id = $1 AND canceled_at IS NOT NULL",
            [Subscription]),
        Rows =/= []
    end),
    case Canceled andalso cancel_at_provider(Subscription) of
        {error, unavailable} -> {error, unavailable};
        _ -> Outcome
    end;
stop_renewal(_, _, Outcome) ->
    Outcome.

valid(<<"subscription.canceled">>, _) ->
    true;
valid(<<"subscription.paid">>, #{<<"paymentId">> := Payment, <<"amountCents">> := Amount,
        <<"periodEnd">> := End}) ->
    is_binary(Payment) andalso is_integer(Amount) andalso Amount > 0
        andalso is_integer(End) andalso End > 0;
valid(<<"payment.refunded">>, #{<<"paymentId">> := Payment}) ->
    is_binary(Payment);
valid(_, _) ->
    false.

once(Connection, EventId, Type, Subscription, Data) ->
    case fin_db:query(Connection,
            "INSERT INTO webhook_events (id) VALUES ($1) ON CONFLICT DO NOTHING", [EventId]) of
        {0, _} ->
            duplicate;
        {1, _} ->
            UserId = case fin_db:query(Connection,
                    "SELECT user_id FROM subscriptions WHERE id = $1 FOR UPDATE",
                    [Subscription]) of
                {1, [{Owner}]} -> Owner;
                {0, []} -> throw({subscription, not_found})
            end,
            ok = change(Connection, Type, Subscription, Data),
            publish(Connection, UserId)
    end.

change(Connection, <<"subscription.canceled">>, Subscription, _) ->
    {1, _} = fin_db:query(Connection,
        "UPDATE subscriptions SET canceled_at = COALESCE(canceled_at, now()) WHERE id = $1",
        [Subscription]),
    ok;
change(Connection, <<"subscription.paid">>, Subscription,
        #{<<"paymentId">> := Payment, <<"amountCents">> := Amount, <<"periodEnd">> := End}) ->
    {_, _} = fin_db:query(Connection,
        "INSERT INTO payments (id, subscription_id, amount_cents, period_end, paid_at) "
        "VALUES ($1, $2, $3, to_timestamp($4::bigint / 1000.0), now()) "
        "ON CONFLICT (id) DO UPDATE SET amount_cents = EXCLUDED.amount_cents, "
        "period_end = EXCLUDED.period_end, paid_at = now() WHERE payments.paid_at IS NULL",
        [Payment, Subscription, Amount, End]),
    settle(Connection, Payment);
change(Connection, <<"payment.refunded">>, Subscription, #{<<"paymentId">> := Payment}) ->
    {_, _} = fin_db:query(Connection,
        "INSERT INTO payments (id, subscription_id, refunded_at) VALUES ($1, $2, now()) "
        "ON CONFLICT (id) DO UPDATE SET refunded_at = COALESCE(payments.refunded_at, now())",
        [Payment, Subscription]),
    settle(Connection, Payment).

settle(Connection, Payment) ->
    {1, [{Amount, Refunded}]} = fin_db:query(Connection,
        "SELECT amount_cents, refunded_at IS NOT NULL FROM payments WHERE id = $1", [Payment]),
    case Amount of
        null ->
            ok;
        _ ->
            Id = <<"payment:", Payment/binary>>,
            _ = fin_ledger:post(Connection, Id, <<"subscription">>,
                [{<<"cash">>, -Amount}, {<<"revenue:subscriptions">>, Amount}]),
            case Refunded of
                true ->
                    _ = fin_ledger:reverse(Connection, <<"refund:", Payment/binary>>, Id),
                    ok;
                false ->
                    ok
            end
    end.

publish(Connection, UserId) ->
    {1, [{Version}]} = fin_db:query(Connection,
        "INSERT INTO entitlements (user_id, version) VALUES ($1, 1) "
        "ON CONFLICT (user_id) DO UPDATE SET version = entitlements.version + 1 "
        "RETURNING version", [UserId]),
    Data = #{userId => UserId, premiumUntil => premium_until(Connection, UserId),
        version => Version},
    fin_outbox:add(Connection, <<"subscription.updated">>, Data).

premium_until(Connection, UserId) ->
    {1, [{Until}]} = fin_db:query(Connection,
        "SELECT " ?MS("max(p.period_end)") " FROM payments p "
        "JOIN subscriptions s ON s.id = p.subscription_id "
        "WHERE s.user_id = $1 AND p.paid_at IS NOT NULL AND p.refunded_at IS NULL "
        "AND p.period_end > now()", [UserId]),
    Until.

latest(Connection, UserId) ->
    case fin_db:query(Connection,
            "SELECT s.id, s.canceled_at IS NOT NULL FROM subscriptions s "
            "WHERE s.user_id = $1 AND EXISTS (SELECT 1 FROM payments p "
            "WHERE p.subscription_id = s.id AND p.paid_at IS NOT NULL) "
            "ORDER BY s.created_at DESC LIMIT 1", [UserId]) of
        {1, [Row]} -> Row;
        {0, []} -> none
    end.

nullable(undefined) -> null;
nullable(Value) -> Value.
