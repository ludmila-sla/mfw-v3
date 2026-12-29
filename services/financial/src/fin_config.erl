-module(fin_config).

-export([load/0]).

-export_type([config/0]).

-type config() :: #{
    http_ip := inet:ip_address(),
    http_port := inet:port_number(),
    pg_host := string(),
    pg_port := inet:port_number(),
    pg_database := string(),
    pg_user := string(),
    pg_password := string(),
    rabbit_host := string(),
    rabbit_port := inet:port_number(),
    rabbit_user := binary(),
    rabbit_password := binary(),
    events_prefix := binary(),
    core_url := string(),
    payment_provider := module() | undefined,
    webhook_secret := binary(),
    plan_price_cents := pos_integer() | undefined,
    outbox_interval := pos_integer(),
    fund_subscription_bps := 0..10000 | undefined,
    fund_ad_bps := 0..10000 | undefined
}.

-spec load() -> config().
load() ->
    #{
        http_ip => ip("MFW_FINANCIAL_HTTP_IP", "127.0.0.1"),
        http_port => port("MFW_FINANCIAL_HTTP_PORT", "8081"),
        pg_host => text("MFW_PG_HOST", "127.0.0.1"),
        pg_port => port("MFW_PG_PORT", "5433"),
        pg_database => text("MFW_PG_DATABASE", "mfw_financial"),
        pg_user => text("MFW_PG_USER", "postgres"),
        pg_password => secret("MFW_PG_PASSWORD", ""),
        rabbit_host => text("MFW_RABBIT_HOST", "127.0.0.1"),
        rabbit_port => port("MFW_RABBIT_PORT", "5673"),
        rabbit_user => binary("MFW_RABBIT_USER", "guest"),
        rabbit_password => unicode:characters_to_binary(secret("MFW_RABBIT_PASSWORD", "guest")),
        events_prefix => binary("MFW_EVENTS_PREFIX", "mfw"),
        core_url => text("MFW_CORE_URL", "http://127.0.0.1:8080/v1"),
        payment_provider => provider("MFW_PAYMENT_PROVIDER"),
        webhook_secret => binary("MFW_PAYMENT_WEBHOOK_SECRET", ""),
        plan_price_cents => optional("MFW_PLAN_PRICE_CENTS"),
        outbox_interval => required("MFW_OUTBOX_INTERVAL_MS", "500"),
        fund_subscription_bps => share("MFW_FUND_SUBSCRIPTION_BPS"),
        fund_ad_bps => share("MFW_FUND_AD_BPS")
    }.

share(Name) ->
    case text(Name, "") of
        "" ->
            undefined;
        Text ->
            case string:to_integer(Text) of
                {Value, ""} when Value >= 0, Value =< 10000 -> Value;
                _ -> error({invalid_config, Name})
            end
    end.

provider(Name) ->
    case text(Name, "") of
        "" -> undefined;
        "fake" ->
            production() andalso error({invalid_config, Name}),
            fin_payment_fake;
        _ -> error({invalid_config, Name})
    end.

optional(Name) ->
    case text(Name, "") of
        "" -> undefined;
        Value -> required(Name, Value)
    end.

required(Name, Default) ->
    case string:to_integer(text(Name, Default)) of
        {Value, ""} when Value > 0 -> Value;
        _ -> error({invalid_config, Name})
    end.

production() ->
    text("MFW_ENV", "development") =:= "production".

secret(Name, Local) ->
    Value = text(Name, Local),
    case production() andalso Value =:= Local of
        true -> error({invalid_config, Name});
        false -> Value
    end.

binary(Name, Default) ->
    unicode:characters_to_binary(text(Name, Default)).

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
