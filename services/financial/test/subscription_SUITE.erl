-module(subscription_SUITE).

-include_lib("stdlib/include/assert.hrl").
-include_lib("amqp_client/include/amqp_client.hrl").

-export([all/0, init_per_suite/1, end_per_suite/1]).
-export([checkout/1, signature/1, paid_and_repeated/1, refund_out_of_order/1, cancel/1,
    events_reach_core_queue/1]).

-define(SECRET, "test-webhook-secret").
-define(PREFIX, <<"mfw_test_subscription">>).

all() ->
    [checkout, signature, paid_and_repeated, refund_out_of_order, cancel,
        events_reach_core_queue].

init_per_suite(Config) ->
    true = os:putenv("MFW_PAYMENT_PROVIDER", "fake"),
    true = os:putenv("MFW_PAYMENT_WEBHOOK_SECRET", ?SECRET),
    true = os:putenv("MFW_PLAN_PRICE_CENTS", "1234"),
    ok = fin_test:start("mfw_financial_test_subscription", ?PREFIX),
    ok = application:set_env(mfw_financial, authenticator, fun
        (<<"Bearer ", User/binary>>) ->
            {ok, #{<<"id">> => User, <<"status">> => <<"active">>}}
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
