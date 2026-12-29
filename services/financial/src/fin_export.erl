-module(fin_export).

-export([of_user/1]).

-define(MS(Column), "(extract(epoch FROM " Column ") * 1000)::bigint").

-spec of_user(binary()) -> map().
of_user(UserId) ->
    Earnings = fin_fund:earnings(UserId),
    fin_db:transaction(fun(Connection) ->
        #{
            subscriptions => subscriptions(Connection, UserId),
            payments => payments(Connection, UserId),
            earnings => Earnings,
            ledger => ledger(Connection, UserId),
            withdrawals => withdrawals(Connection, UserId),
            readingTime => reading_time(Connection, UserId)
        }
    end).

subscriptions(Connection, UserId) ->
    {_, Rows} = fin_db:query(Connection,
        ["SELECT id, ", ?MS("created_at"), ", ", ?MS("canceled_at"),
         " FROM subscriptions WHERE user_id = $1 ORDER BY created_at, id"], [UserId]),
    [#{id => Id, createdAt => Created, canceledAt => Canceled}
        || {Id, Created, Canceled} <- Rows].

payments(Connection, UserId) ->
    {_, Rows} = fin_db:query(Connection,
        ["SELECT p.id, p.subscription_id, p.amount_cents, ", ?MS("p.paid_at"), ", ",
         ?MS("p.period_end"), ", ", ?MS("p.refunded_at"),
         " FROM payments p JOIN subscriptions s ON s.id = p.subscription_id"
         " WHERE s.user_id = $1 ORDER BY p.paid_at, p.id"], [UserId]),
    [#{id => Id, subscriptionId => Subscription, amountCents => Amount, paidAt => Paid,
        periodEnd => End, refundedAt => Refunded}
        || {Id, Subscription, Amount, Paid, End, Refunded} <- Rows].

ledger(Connection, UserId) ->
    Available = <<"author:", UserId/binary>>,
    {_, Rows} = fin_db:query(Connection,
        ["SELECT t.kind, e.account, e.amount_cents, ", ?MS("t.created_at"),
         " FROM ledger_entries e JOIN ledger_transactions t ON t.id = e.transaction_id"
         " WHERE e.account IN ($1, $2) ORDER BY e.id"],
        [Available, <<"pending:", UserId/binary>>]),
    [#{kind => Kind, balance => balance(Account, Available), amountCents => Amount,
        createdAt => Created} || {Kind, Account, Amount, Created} <- Rows].

balance(Account, Account) -> <<"available">>;
balance(_, _) -> <<"pending">>.

withdrawals(Connection, UserId) ->
    {_, Rows} = fin_db:query(Connection,
        ["SELECT id, amount_cents, pix_key, status, ", ?MS("created_at"),
         " FROM withdrawals WHERE author_id = $1 ORDER BY created_at, id"], [UserId]),
    [#{id => Id, amountCents => Amount, pixKey => Key, status => Status, createdAt => Created}
        || {Id, Amount, Key, Status, Created} <- Rows].

reading_time(Connection, UserId) ->
    {_, Rows} = fin_db:query(Connection,
        ["SELECT book_id, chapter_id, milliseconds, ", ?MS("occurred_at"),
         " FROM reading_credits WHERE user_id = $1 ORDER BY occurred_at, event_id"], [UserId]),
    [#{bookId => Book, chapterId => Chapter, milliseconds => Time, occurredAt => At}
        || {Book, Chapter, Time, At} <- Rows].
