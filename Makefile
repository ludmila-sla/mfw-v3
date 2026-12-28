.PHONY: check deps web infra core financial
.NOTPARALLEL:

check: deps web core financial

deps:
	pnpm install --frozen-lockfile

web:
	pnpm build
	pnpm --filter web typecheck
	pnpm test
	pnpm --filter web e2e

infra:
	docker compose -f infra/compose.yaml up -d --wait

core: infra
	cd services/core && rebar3 ct
	cd services/core && rebar3 dialyzer

financial: infra
	cd services/financial && rebar3 ct
	cd services/financial && rebar3 dialyzer
