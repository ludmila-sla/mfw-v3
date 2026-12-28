CREATE TABLE periods (
    month text PRIMARY KEY CHECK (month ~ '^\d{4}-(0[1-9]|1[0-2])$'),
    ad_revenue_cents bigint NOT NULL CHECK (ad_revenue_cents >= 0),
    subscription_revenue_cents bigint NOT NULL,
    fund_cents bigint NOT NULL CHECK (fund_cents >= 0),
    total_milliseconds bigint NOT NULL,
    closed_at timestamptz NOT NULL DEFAULT now(),
    released_at timestamptz
);

CREATE TABLE earnings (
    month text NOT NULL REFERENCES periods (month),
    author_id text NOT NULL,
    milliseconds bigint NOT NULL,
    amount_cents bigint NOT NULL CHECK (amount_cents >= 0),
    PRIMARY KEY (month, author_id)
);

CREATE INDEX earnings_author ON earnings (author_id, month DESC);

CREATE TABLE withdrawals (
    id text PRIMARY KEY,
    author_id text NOT NULL,
    amount_cents bigint NOT NULL CHECK (amount_cents > 0),
    pix_key text NOT NULL,
    status text NOT NULL CHECK (status IN ('requested', 'paid', 'failed')),
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX withdrawals_author ON withdrawals (author_id, created_at DESC);
