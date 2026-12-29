-module(subscription_SUITE).

-include_lib("stdlib/include/assert.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([checkout/1, signature/1, paid_and_repeated/1, refund_out_of_order/1, cancel/1,
    events_reach_core_queue/1, account_deletion_cancels/1]).
-export([deletion_cancels_pending_checkout/1, scheduled_deletion_refuses_checkout/1,
    provider_failure_is_retried/1, export_holds_only_own_data/1]).

-define(SECRET, "test-webhook-secret").
-define(PREFIX, <<"mfw_test_subscription">>).

all() ->
    [checkout, signature, paid_and_repeated, refund_out_of_order, cancel,
        events_reach_core_queue, account_deletion_cancels, deletion_cancels_pending_checkout,
        scheduled_deletion_refuses_checkout, provider_failure_is_retried,
        export_holds_only_own_data].

init_per_suite(Config) ->
    true = os:putenv("MFW_PAYMENT_PROVIDER", "fake"),
    true = os:putenv("MFW_PAYMENT_WEBHOOK_SECRET", ?SECRET),
    true = os:putenv("MFW_PLAN_PRICE_CENTS", "1234"),
    ok = fin_test:start("mfw_financial_test_subscription", ?PREFIX),
    ok = application:set_env(mfw_financial, authenticator, fun
        (<<"Bearer ", User/binary>>) ->
            DeleteAt = case User of
                <<"leaving">> -> <<"2027-01-28T12:00:00Z">>;
                _ -> null
            end,
            {ok, #{<<"id">> => User, <<"status">> => <<"active">>, <<"deleteAt">> => DeleteAt}}
    end),
    Config.

end_per_suite(_Config) ->
    ok = application:unset_env(mfw_financial, authenticator),
    [true = os:unsetenv(Name) || Name <- ["MFW_PAYMENT_PROVIDER",
        "MFW_PAYMENT_WEBHOOK_SECRET", "MFW_PLAN_PRICE_CENTS"]],
    ok = fin_test:stop("mfw_financial_test_subscription", ?PREFIX).

checkout(_Config) ->
    ?assertMatch({200, #{<<"status">> := <<"inactive">>, <<"priceCents">> := 1234}},
        api(get, "ana")),
    ?assertMatch({201, #{<<"checkoutUrl">> := _, <<"subscriptionId">> := _}}, api(post, "ana")),
    ?assertMatch({401, _}, api(get, none)).

signature(_Config) ->
    Body = iolist_to_binary(json:encode(#{id => <<"x">>})),
    Now = erlang:system_time(second),
    ?assertMatch({401, _}, deliver(Body, fin_signature:sign(<<"wrong">>, Now, Body))),
    ?assertMatch({401, _},
        deliver(Body, fin_signature:sign(<<?SECRET>>, Now - 3600, Body))),
    ?assertMatch({401, _}, deliver(Body, <<"t=abc">>)),
    ?assertMatch({400, _}, deliver(Body, fin_signature:sign(<<?SECRET>>, Now, Body))),
    ?assertEqual([], fin_test:sql("SELECT id FROM webhook_events")).

paid_and_repeated(_Config) ->
    Id = start("bia"),
    Paid = paid(<<"e1">>, Id, <<"pay1">>),
    ?assertMatch({204, _}, webhook(Paid)),
    ?assertMatch({204, _}, webhook(Paid)),
    ?assertMatch({204, _}, webhook(paid(<<"e1b">>, Id, <<"pay1">>))),
    ?assertMatch({200, #{<<"status">> := <<"active">>}}, api(get, "bia")),
    ?assertMatch({409, _}, api(post, "bia")),
    ?assertEqual(1234, fin_ledger:balance(<<"revenue:subscriptions">>)),
    ?assertMatch({404, _}, webhook(paid(<<"e2">>, <<"missing">>, <<"pay9">>))),
    ?assertEqual([], fin_test:sql("SELECT id FROM webhook_events WHERE id = 'e2'")).

refund_out_of_order(_Config) ->
    Before = fin_ledger:balance(<<"revenue:subscriptions">>),
    Id = start("caio"),
    Refund = #{id => <<"r1">>, type => <<"payment.refunded">>,
        data => #{subscriptionId => Id, paymentId => <<"pay2">>}},
    ?assertMatch({204, _}, webhook(Refund)),
    ?assertMatch({204, _}, webhook(paid(<<"e3">>, Id, <<"pay2">>))),
    ?assertMatch({200, #{<<"status">> := <<"inactive">>, <<"premiumUntil">> := null}},
        api(get, "caio")),
    ?assertEqual(Before, fin_ledger:balance(<<"revenue:subscriptions">>)).

account_deletion_cancels(_Config) ->
    Id = start("duda"),
    ?assertMatch({204, _}, webhook(paid(<<"e-duda">>, Id, <<"pay-duda">>))),
    {ok, Channel} = amqp_connection:open_channel(fin_dependency:connection(fin_broker)),
    #{exchange := Exchange} = fin_broker:names(?PREFIX),
    Event = #{id => <<"deletion-duda">>, type => <<"account.deletion_requested">>,
        data => #{userId => <<"duda">>}},
    ok = amqp_channel:call(Channel,
        #'basic.publish'{exchange = Exchange, routing_key = <<"account.deletion_requested">>},
        #amqp_msg{payload = iolist_to_binary(json:encode(Event))}),
    ok = amqp_channel:close(Channel),
    ok = fin_test:wait_until(fun() ->
        {200, #{<<"status">> := Status}} = api(get, "duda"),
        Status =:= <<"canceled">>
    end),
    ?assertEqual(duplicate, fin_events:handle(json:decode(iolist_to_binary(json:encode(Event))))),
    ?assertEqual(processed, fin_events:handle(#{<<"id">> => <<"deletion-none">>,
        <<"type">> => <<"account.deletion_requested">>,
        <<"data">> => #{<<"userId">> => <<"nobody">>}})).

deletion_cancels_pending_checkout(_Config) ->
    Id = start("edu"),
    ?assertEqual(processed, fin_events:handle(deletion(<<"deletion-edu">>, <<"edu">>))),
    ?assertEqual([{true}], canceled(Id)),
    ?assertMatch({204, _}, webhook(paid(<<"e-edu">>, Id, <<"pay-edu">>))),
    ?assertMatch({200, #{<<"status">> := <<"canceled">>}}, api(get, "edu")).

scheduled_deletion_refuses_checkout(_Config) ->
    ?assertMatch({409, _}, api(post, "leaving")).

provider_failure_is_retried(_Config) ->
    Id = start("fabi"),
    Config = persistent_term:get(fin_config),
    Event = deletion(<<"deletion-fabi">>, <<"fabi">>),
    persistent_term:put(fin_config, Config#{payment_provider := undefined}),
    try
        ?assertThrow(unavailable, fin_events:handle(Event)),
        ?assertEqual([{false}], canceled(Id))
    after
        persistent_term:put(fin_config, Config)
    end,
    ?assertEqual(processed, fin_events:handle(Event)),
    ?assertEqual([{true}], canceled(Id)).

export_holds_only_own_data(_Config) ->
    Mine = start("gil"),
    Theirs = start("hugo"),
    ?assertMatch({204, _}, webhook(paid(<<"e-gil">>, Mine, <<"pay-gil">>))),
    ?assertMatch({204, _}, webhook(paid(<<"e-hugo">>, Theirs, <<"pay-hugo">>))),
    seed_author("gil", "gil@pix.example", "2001-01"),
    seed_author("hugo", "hugo@pix.example", "2001-02"),
    {200, Export} = export("gil"),
    #{<<"subscriptions">> := [#{<<"id">> := Mine, <<"canceledAt">> := null}],
        <<"payments">> := [#{<<"id">> := <<"pay-gil">>, <<"amountCents">> := 1234}],
        <<"earnings">> := #{<<"availableCents">> := 0, <<"pendingCents">> := 0,
            <<"periods">> := [#{<<"month">> := <<"2001-01">>, <<"amountCents">> := 500}]},
        <<"ledger">> := Ledger,
        <<"withdrawals">> := Withdrawals,
        <<"readingTime">> := [#{<<"bookId">> := <<"book-gil">>, <<"milliseconds">> := 1000}]
    } = Export,
    ?assertEqual(52, length(Withdrawals)),
    ?assertMatch(#{<<"pixKey">> := <<"gil@pix.example">>}, hd(Withdrawals)),
    ?assertEqual([{<<"available">>, 900}, {<<"available">>, -900}],
        [{Balance, Amount} || #{<<"balance">> := Balance, <<"amountCents">> := Amount} <- Ledger]),
    Text = iolist_to_binary(json:encode(Export)),
    ?assertEqual(nomatch, binary:match(Text, <<"hugo">>)),
    ?assertEqual(nomatch, binary:match(Text, Theirs)),
    ?assertMatch({401, _}, export(none)).

seed_author(User, Key, Month) ->
    Author = list_to_binary(User),
    Account = <<"author:", Author/binary>>,
    [fin_db:transaction(fun(C) -> fin_ledger:post(C, <<Kind/binary, ":", Author/binary>>, Kind,
        [{Account, Amount}, {<<"payout">>, -Amount}]) end)
        || {Kind, Amount} <- [{<<"release">>, 900}, {<<"withdrawal">>, -900}]],
    [] = fin_test:sql(["INSERT INTO periods (month, ad_revenue_cents, "
        "subscription_revenue_cents, fund_cents, total_milliseconds) VALUES ('", Month,
        "', 0, 0, 0, 1000)"]),
    [] = fin_test:sql(["INSERT INTO earnings VALUES ('", Month, "', '", User, "', 1000, 500)"]),
    [] = fin_test:sql(["INSERT INTO withdrawals (id, author_id, amount_cents, pix_key, status) "
        "SELECT '", User, "-' || n, '", User, "', 1, '", Key,
        "', 'paid' FROM generate_series(1, 52) n"]),
    [] = fin_test:sql(["INSERT INTO processed_events (event_id, type) VALUES ('read-", User,
        "', 'reading.credited')"]),
    [] = fin_test:sql(["INSERT INTO reading_credits VALUES ('read-", User, "', '", User,
        "', 'book-", User, "', 'chapter', 'someone', 1000, now())"]).

export(User) ->
    Headers = case User of
        none -> [];
        _ -> [{"authorization", "Bearer " ++ User}]
    end,
    request(get, {url("/v1/export"), Headers}).

deletion(Id, User) ->
    #{<<"id">> => Id, <<"type">> => <<"account.deletion_requested">>,
        <<"data">> => #{<<"userId">> => User}}.

canceled(Subscription) ->
    fin_test:sql("SELECT canceled_at IS NOT NULL FROM subscriptions WHERE id = '"
        ++ binary_to_list(Subscription) ++ "'").

cancel(_Config) ->
    ?assertMatch({404, _}, api(delete, "nobody")),
    ?assertMatch({204, _}, api(delete, "bia")),
    ?assertMatch({200, #{<<"status">> := <<"canceled">>, <<"premiumUntil">> := Until}}
        when is_integer(Until), api(get, "bia")).

events_reach_core_queue(_Config) ->
    ok = fin_test:wait_until(fun() ->
        fin_test:sql("SELECT id FROM outbox WHERE sent_at IS NULL") =:= []
    end),
    {ok, Channel} = amqp_connection:open_channel(fin_dependency:connection(fin_broker)),
    #{core := Queue} = fin_broker:names(?PREFIX),
    {#'basic.get_ok'{}, #amqp_msg{payload = Payload}} =
        amqp_channel:call(Channel, #'basic.get'{queue = Queue, no_ack = true}),
    ?assertMatch(#{<<"type">> := <<"subscription.updated">>,
        <<"source">> := <<"financial">>, <<"data">> := #{<<"version">> := 1}},
        json:decode(Payload)),
    ok = amqp_channel:close(Channel).

start(User) ->
    {201, #{<<"subscriptionId">> := Id}} = api(post, User),
    Id.

paid(EventId, Subscription, Payment) ->
    End = erlang:system_time(millisecond) + 30 * 86400000,
    #{id => EventId, type => <<"subscription.paid">>,
        data => #{subscriptionId => Subscription, paymentId => Payment,
            amountCents => 1234, periodEnd => End}}.

url(Path) ->
    "http://127.0.0.1:" ++ integer_to_list(ranch:get_port(fin_http)) ++ Path.

api(Method, User) ->
    Headers = case User of
        none -> [];
        _ -> [{"authorization", "Bearer " ++ User}]
    end,
    Request = case Method of
        post -> {url("/v1/subscription"), Headers, "application/json", <<"{}">>};
        _ -> {url("/v1/subscription"), Headers}
    end,
    request(Method, Request).

webhook(Event) ->
    Body = iolist_to_binary(json:encode(Event)),
    deliver(Body, fin_signature:sign(<<?SECRET>>, erlang:system_time(second), Body)).

deliver(Body, Signature) ->
    request(post, {url("/v1/webhooks/payments"),
        [{"x-signature", binary_to_list(Signature)}], "application/json", Body}).

request(Method, Request) ->
    {ok, {{_, Status, _}, _, Body}} = httpc:request(Method, Request, [],
        [{body_format, binary}]),
    case Body of
        <<>> -> {Status, none};
        _ -> {Status, json:decode(Body)}
    end.
