-module(mfw_config).

-export([load/0]).

-export_type([config/0]).

-type config() :: #{
    http_ip := inet:ip_address(),
    http_port := inet:port_number(),
    mongo_host := string(),
    mongo_port := inet:port_number(),
    mongo_database := binary(),
    redis_host := string(),
    redis_port := inet:port_number(),
    rabbit_host := string(),
    rabbit_port := inet:port_number(),
    rabbit_user := binary(),
    rabbit_password := binary(),
    outbox_interval := pos_integer(),
    google_client_id := binary(),
    google_jwks_url := string(),
    s3_endpoint := binary(),
    s3_public_endpoint := binary(),
    s3_access_key := binary(),
    s3_secret_key := binary(),
    s3_region := binary(),
    s3_bucket := binary(),
    trust_proxy := boolean(),
    job_interval := pos_integer(),
    ban_key := binary(),
    support_email := binary(),
    ban_retention_days := pos_integer(),
    evidence_retention_days := pos_integer(),
    reading_heartbeat_seconds := pos_integer(),
    reading_idle_seconds := pos_integer(),
    reading_daily_limit_seconds := pos_integer(),
    ad_every_chapters := pos_integer(),
    offline_device_limit := pos_integer(),
    offline_days := pos_integer(),
    fake_sms := boolean()
}.

-spec load() -> config().
load() ->
    #{
        http_ip => ip("MFW_HTTP_IP", "127.0.0.1"),
        http_port => port("MFW_HTTP_PORT", "8080"),
        mongo_host => text("MFW_MONGO_HOST", "127.0.0.1"),
        mongo_port => port("MFW_MONGO_PORT", "27018"),
        mongo_database => unicode:characters_to_binary(text("MFW_MONGO_DATABASE", "mfw")),
        redis_host => text("MFW_REDIS_HOST", "127.0.0.1"),
        redis_port => port("MFW_REDIS_PORT", "6380"),
        rabbit_host => text("MFW_RABBIT_HOST", "127.0.0.1"),
        rabbit_port => port("MFW_RABBIT_PORT", "5673"),
        rabbit_user => binary("MFW_RABBIT_USER", "guest"),
        rabbit_password => secret("MFW_RABBIT_PASSWORD", "guest"),
        outbox_interval => milliseconds("MFW_OUTBOX_INTERVAL_MS", "500"),
        google_client_id => secret("MFW_GOOGLE_CLIENT_ID", ""),
        google_jwks_url => jwks_url(
            "MFW_GOOGLE_JWKS_URL", "https://www.googleapis.com/oauth2/v3/certs"
        ),
        s3_endpoint => binary("MFW_S3_ENDPOINT", "http://127.0.0.1:8334"),
        s3_public_endpoint => binary(
            "MFW_S3_PUBLIC_ENDPOINT", text("MFW_S3_ENDPOINT", "http://127.0.0.1:8334")
        ),
        s3_access_key => secret("MFW_S3_ACCESS_KEY", "mfw"),
        s3_secret_key => secret("MFW_S3_SECRET_KEY", "mfw-local-only"),
        s3_region => binary("MFW_S3_REGION", "us-east-1"),
        s3_bucket => binary("MFW_S3_BUCKET", "mfw"),
        trust_proxy => flag("MFW_TRUST_PROXY"),
        job_interval => seconds("MFW_JOB_INTERVAL_SECONDS", "3600") * 1000,
        ban_key => secret("MFW_BAN_KEY", "mfw-local-only"),
        support_email => unicode:characters_to_binary(text("MFW_SUPPORT_EMAIL", "suporte@mfw.local")),
        ban_retention_days => seconds("MFW_BAN_RETENTION_DAYS", "730"),
        evidence_retention_days => seconds("MFW_EVIDENCE_RETENTION_DAYS", "180"),
        reading_heartbeat_seconds => seconds("MFW_READING_HEARTBEAT_SECONDS", "30"),
        reading_idle_seconds => seconds("MFW_READING_IDLE_SECONDS", "120"),
        reading_daily_limit_seconds => seconds("MFW_READING_DAILY_LIMIT_SECONDS", "57600"),
        ad_every_chapters => 3,
        offline_device_limit => seconds("MFW_OFFLINE_DEVICE_LIMIT", "3"),
        offline_days => seconds("MFW_OFFLINE_DAYS", "7"),
        fake_sms => not production()
    }.

production() ->
    text("MFW_ENV", "development") =:= "production".

secret(Name, Local) ->
    Value = text(Name, Local),
    case production() andalso Value =:= Local of
        true -> error({invalid_config, Name});
        false -> unicode:characters_to_binary(Value)
    end.

milliseconds(Name, Default) ->
    case string:to_integer(text(Name, Default)) of
        {Value, ""} when Value > 0 -> Value;
        _ -> error({invalid_config, Name})
    end.

seconds(Name, Default) ->
    case string:to_integer(text(Name, Default)) of
        {Seconds, ""} when Seconds > 0 -> Seconds;
        _ -> error({invalid_config, Name})
    end.

binary(Name, Default) ->
    unicode:characters_to_binary(text(Name, Default)).

flag(Name) ->
    case text(Name, "false") of
        "true" -> true;
        "false" -> false;
        _ -> error({invalid_config, Name})
    end.

jwks_url(Name, Default) ->
    case text(Name, Default) of
        "https://" ++ _ = Url -> Url;
        "http://127.0.0.1:" ++ _ = Url -> Url;
        _ -> error({invalid_config, Name})
    end.

text(Name, Default) ->
    case os:getenv(Name) of
        false -> Default;
        "" -> Default;
        Value -> Value
    end.

port(Name, Default) ->
    case string:to_integer(text(Name, Default)) of
        {Port, ""} when Port >= 0, Port =< 65535 -> Port;
        _ -> error({invalid_config, Name})
    end.

ip(Name, Default) ->
    case inet:parse_address(text(Name, Default)) of
        {ok, Address} -> Address;
        {error, einval} -> error({invalid_config, Name})
    end.
