# MFW — Rede Social Literária

Rede social para quem escreve, lê e compartilha histórias, com publicidade, assinatura mensal e remuneração de autores pelo tempo de leitura.

**Situação:** implementado para desenvolvimento local; **não publicado**. Faltam provedores reais de SMS e pagamento (ver [Limitações](#limitações)).

## Funcionalidades

| Área | O que existe | Detalhes |
|---|---|---|
| Contas | Login com Google, celular verificado por SMS, idade mínima de 13 anos | [contas](docs/contas.md) |
| Perfis | Perfil público, biografia e foto | [perfis](docs/perfis.md) |
| Escrita | Estúdio do autor: capítulos, rascunho, publicação, capa, classificação e avisos, estatísticas de leitura | [livros](docs/livros.md) |
| Leitura | Leitor personalizável (fonte, temas claro, escuro e sépia), progresso sincronizado, marcadores | [biblioteca](docs/biblioteca.md) |
| Biblioteca | Favoritos, histórico, listas públicas e privadas | [biblioteca](docs/biblioteca.md) |
| Descoberta | Busca por título, tag e autor, categorias | [busca](docs/busca.md) |
| Social | Seguir, bloquear, comentários por parágrafo ou capítulo com spoiler, avaliações, novidades, notificações | [social](docs/social.md), [comentários](docs/comentarios.md), [notificações](docs/notificacoes.md) |
| Moderação | Denúncias, painel administrativo, processo de plágio com recurso, banimento | [administração](docs/administracao.md), [denúncias](docs/denuncias.md), [plágio](docs/plagio.md) |
| Conteúdo 18+ | Só para maiores que ativam a opção na conta | [contas](docs/contas.md) |
| Monetização | Assinatura, anúncios, fundo dos autores, saque por PIX | [financeiro](docs/financeiro.md), [publicidade](docs/publicidade.md) |
| Offline (mobile) | Download de capítulos para assinantes | |
| LGPD | Exportação dos dados e exclusão de conta com prazo de 30 dias | |

O app mobile cobre descoberta, leitura, social e offline; ainda não foi testado em aparelho físico.

## Como funciona

```
Web (Next.js)  ─┐
                ├─► Core (Erlang) ──► MongoDB · Redis · S3
Mobile (Expo)  ─┘        │  ▲
                         ▼  │ HTTP (sessão)
                      RabbitMQ
                         │
Web ──────────────► Financial (Erlang) ──► PostgreSQL
```

- **Core:** contas, obras, leitura, social e moderação. Sessões no Redis, arquivos no S3 (SeaweedFS), enviados por URL assinada.
- **Financial:** assinaturas, ledger, fundo dos autores e saques, com banco próprio; não acessa MongoDB nem Redis.
- **Eventos:** o Core grava o evento em um outbox na mesma transação da mudança e o publica no RabbitMQ. A entrega é ao menos uma vez e os consumidores ignoram repetidos ([eventos](docs/eventos.md)).
- **Remuneração:** o leitor envia sinais enquanto lê; o Core credita o [tempo elegível](docs/leitura.md) e publica `reading.credited`. No fechamento mensal, o Financial divide o fundo em proporção ao tempo de cada autor.
- **Contratos:** as APIs são definidas em OpenAPI (`packages/contracts`), de onde sai o cliente usado por web e mobile.

## Estrutura

| Caminho | Conteúdo |
|---|---|
| `apps/web` | Next.js |
| `apps/mobile` | Expo / React Native |
| `services/core`, `services/financial` | Serviços Erlang/OTP |
| `packages/contracts`, `packages/design-tokens` | Contratos OpenAPI e temas |
| `infra/` | Dependências locais em Docker |
| `deploy/` | Produção em uma VPS com nginx e systemd |
| `docs/` | Regras por área e [especificação do produto](docs/especificacao.md) |

## Como executar

### Requisitos

Node 26, pnpm 12.31, Erlang/OTP 29, rebar3 3.28, Docker com Compose e Google Chrome (testes E2E).

### Passos

```sh
# 1. Dependências
pnpm install

# 2. MongoDB, PostgreSQL, Redis, RabbitMQ e S3
docker compose -f infra/compose.yaml up -d --wait

# 3. Core (porta 8080), em um terminal
cd services/core && rebar3 shell

# 4. Financial (porta 8081), em outro terminal
cd services/financial && MFW_PAYMENT_PROVIDER=fake rebar3 shell

# 5. Web (http://localhost:3000), em outro terminal
pnpm dev
```

`GET http://127.0.0.1:8080/v1/health` responde 200 quando o Core está pronto.

### Entrar em desenvolvimento

- **Google:** o login exige um client ID. Defina `MFW_GOOGLE_CLIENT_ID` no Core e no web; sem ele, o login fica indisponível.
- **SMS:** é simulado. Leia o código, válido por 10 minutos:

      docker compose -f infra/compose.yaml exec redis redis-cli get "fake-sms:+5511999999999"

- **Primeiro administrador:** no shell do Core, `mfw_admin:grant(<<"usuario">>, <<"admin">>).`

### Variáveis opcionais

| Variável | Onde | Efeito |
|---|---|---|
| `MFW_PLAN_PRICE_CENTS` | Financial | Preço do plano; sem ela não há venda |
| `MFW_FUND_SUBSCRIPTION_BPS`, `MFW_FUND_AD_BPS` | Financial | Percentuais do fundo (10000 = 100%); sem eles não há fechamento |
| `MFW_ADSENSE_CLIENT`, `MFW_ADSENSE_SLOT` | Web | Ativa os anúncios |

As demais estão em [`services/core/README.md`](services/core/README.md).

### Mobile

```sh
pnpm --filter mobile dev
```

A API padrão é `http://10.0.2.2:8080/v1` (emulador Android); mude com `EXPO_PUBLIC_CORE_URL`. O login Google exige `EXPO_PUBLIC_GOOGLE_CLIENT_ID` e um development build (não funciona no Expo Go).

## Testes

```sh
make check      # tudo, como no CI
make web        # build, typecheck, testes e E2E do web
make core       # Common Test e Dialyzer do Core
make financial  # Common Test e Dialyzer do Financial
make remote     # envia por rsync e roda o check em lutharen-mfw (ou ALVO=web)
```

Os testes E2E usam um Core simulado. O GitHub Actions roda `make check` em pull requests e na `main`.

Teste de carga, com o Core no ar e obras publicadas: `node scripts/load-test.mjs`.

## Produção e operação

- Publicação, rollback, backup e restauração: [`deploy/README.md`](deploy/README.md).
- Logs e métricas: [observabilidade](docs/observabilidade.md).

## Limitações

- Sem provedor real de SMS: em produção o cadastro não conclui.
- Sem provedor real de pagamento e PIX: não há assinatura em produção.
- O proxy de produção ainda não expõe o Financial, então o webhook de pagamento não chega.
- Alertas e agendamento de backup não estão configurados.
- Publicidade depende de conta aprovada no AdSense; não há AdMob no mobile.
- Domínio e valores comerciais ainda não definidos.

Andamento detalhado: [`docs/dev-workflow/STATUS.md`](docs/dev-workflow/STATUS.md).
