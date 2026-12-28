# Core

Serviço Erlang/OTP com MongoDB e Redis. Contrato em `packages/contracts/openapi/core.yaml`.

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
| `MFW_GOOGLE_JWKS_URL` | chaves públicas do Google |
| `MFW_TRUST_PROXY` | `false`; com `true`, o IP do limite de taxa é o último de `X-Forwarded-For` |

O web usa `MFW_CORE_URL` (padrão `http://127.0.0.1:8080/v1`) e `MFW_GOOGLE_CLIENT_ID`. Sem `MFW_TRUST_PROXY=true`, todos os acessos pelo web contam como um só IP.

O SMS é falso: o código fica no Redis, em `fake-sms:<telefone>`, por 10 minutos.
