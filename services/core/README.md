# Core

Serviço Erlang/OTP com MongoDB, Redis, RabbitMQ e storage S3. Contrato em `packages/contracts/openapi/core.yaml`.

Na raiz do repositório:

    docker compose -f infra/compose.yaml up -d --wait

Nesta pasta:

    rebar3 shell
    rebar3 ct
    rebar3 dialyzer

`GET /v1/health` responde 200 quando MongoDB e Redis respondem, e 503 caso contrário.

| Variável | Padrão |
|---|---|
| `MFW_HTTP_IP` | `127.0.0.1` |
| `MFW_HTTP_PORT` | `8080` |
| `MFW_MONGO_HOST` | `127.0.0.1` |
| `MFW_MONGO_PORT` | `27018` |
| `MFW_MONGO_DATABASE` | `mfw` |
| `MFW_REDIS_HOST` | `127.0.0.1` |
| `MFW_REDIS_PORT` | `6380` |
| `MFW_GOOGLE_CLIENT_ID` | vazio (login responde 503) |
| `MFW_SUPPORT_EMAIL` (também no web) | `suporte@mfw.local`; endereço de recurso contra ban |
| `MFW_GOOGLE_JWKS_URL` | chaves públicas do Google |
| `MFW_TRUST_PROXY` | `false`; com `true`, o IP do limite de taxa é o último de `X-Forwarded-For` |
| `MFW_RABBIT_HOST`, `MFW_RABBIT_PORT` | `127.0.0.1`, `5673` |
| `MFW_RABBIT_USER`, `MFW_RABBIT_PASSWORD` | `guest` (só local) |
| `MFW_S3_ENDPOINT`, `MFW_S3_PUBLIC_ENDPOINT` | `http://127.0.0.1:8334` |
| `MFW_S3_ACCESS_KEY`, `MFW_S3_SECRET_KEY`, `MFW_BAN_KEY` | valores locais |
| `MFW_S3_REGION`, `MFW_S3_BUCKET` | `us-east-1`, `mfw` |
| `MFW_METRICS_TOKEN` | vazio (`/metrics` responde 404) |
| `MFW_OUTBOX_INTERVAL_MS`, `MFW_JOB_INTERVAL_SECONDS` | `500`, `3600` |
| `MFW_BAN_RETENTION_DAYS`, `MFW_EVIDENCE_RETENTION_DAYS` | `730`, `180` |
| `MFW_READING_HEARTBEAT_SECONDS`, `MFW_READING_IDLE_SECONDS`, `MFW_READING_DAILY_LIMIT_SECONDS` | `30`, `120`, `57600` |
| `MFW_OFFLINE_DEVICE_LIMIT`, `MFW_OFFLINE_DAYS` | `3`, `7` |
| `MFW_ENV` | `development`; com `production`, recusa segredos locais e desliga o SMS falso |

O web usa `MFW_CORE_URL` (padrão `http://127.0.0.1:8080/v1`) e `MFW_GOOGLE_CLIENT_ID`. Sem `MFW_TRUST_PROXY=true`, todos os acessos pelo web contam como um só IP.

Fora de produção o SMS é falso: o código fica no Redis, em `fake-sms:<telefone>`, por 10 minutos.
