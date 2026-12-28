-module(fin_payment_fake).

-export([checkout/2, cancel/1, payout/3]).

-spec checkout(binary(), pos_integer()) -> {ok, binary()}.
checkout(SubscriptionId, _PriceCents) ->
    {ok, <<"https://pagamento.invalid/checkout/", SubscriptionId/binary>>}.

-spec cancel(binary()) -> ok.
cancel(_SubscriptionId) ->
    ok.

-spec payout(binary(), pos_integer(), binary()) -> paid | failed.
payout(_WithdrawalId, _AmountCents, <<"recusar@", _/binary>>) ->
    failed;
payout(_WithdrawalId, _AmountCents, _PixKey) ->
    paid.
