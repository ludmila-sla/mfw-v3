CREATE TABLE processed_events (
    event_id text PRIMARY KEY,
    type text NOT NULL,
    processed_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE reading_credits (
    event_id text PRIMARY KEY REFERENCES processed_events (event_id),
    user_id text NOT NULL,
    book_id text NOT NULL,
    chapter_id text NOT NULL,
    author_id text NOT NULL,
    milliseconds bigint NOT NULL CHECK (milliseconds > 0),
    occurred_at timestamptz NOT NULL
);

CREATE INDEX reading_credits_period ON reading_credits (occurred_at, author_id);
