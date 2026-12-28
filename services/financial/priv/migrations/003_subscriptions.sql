CREATE TABLE subscriptions (
    id text PRIMARY KEY,
    user_id text NOT NULL,
    canceled_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX subscriptions_user ON subscriptions (user_id, created_at DESC);

CREATE TABLE payments (
    id text PRIMARY KEY,
    subscription_id text NOT NULL REFERENCES subscriptions (id),
    amount_cents bigint CHECK (amount_cents > 0),
    period_end timestamptz,
    refunded_at timestamptz,
    paid_at timestamptz
);

CREATE INDEX payments_subscription ON payments (subscription_id);

CREATE TABLE entitlements (
    user_id text PRIMARY KEY,
    version bigint NOT NULL
);

CREATE TABLE webhook_events (
    id text PRIMARY KEY,
    received_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE outbox (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    type text NOT NULL,
    data jsonb NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    sent_at timestamptz
);

CREATE INDEX outbox_pending ON outbox (created_at) WHERE sent_at IS NULL;
