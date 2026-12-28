# @mfw/contracts

- `openapi/core.yaml`: API HTTP do Core. `openapi/events.yaml`: envelope de eventos.
- `src/generated/`: gerado por `pnpm generate`; não editar.
- `pnpm test`: lint, geração sem diff, tipos e cliente.

## Versionamento

- HTTP: versão principal no caminho (`/v1`); `info.version` segue semver.
- Compatível (minor): novo endpoint, campo opcional na requisição, campo novo na resposta.
- Incompatível (nova versão principal): remover ou renomear campo, mudar tipo, tornar campo obrigatório na requisição, novo significado para código de erro.
- Clientes ignoram campos desconhecidos e tratam código de erro desconhecido como `internal`.
- Eventos: `version` por `type`; mudança incompatível incrementa e o produtor publica as duas até os consumidores migrarem, ambas com o mesmo `id`. Cada consumidor trata uma só versão por `type` e filtra antes de deduplicar.
