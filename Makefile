.PHONY: check deps web infra core financial sync remote
.NOTPARALLEL:

REMOTE ?= lutharen-mfw
REMOTE_DIR ?= mfw
ALVO ?= check

check: deps web core financial

deps:
	pnpm install --frozen-lockfile

web:
	pnpm build
	pnpm --filter web typecheck
	pnpm test
	pnpm --filter web e2e

#infra:
#	docker compose -f infra/compose.yaml up -d --wait

core: infra
	cd services/core && rebar3 ct
	cd services/core && rebar3 dialyzer

financial: infra
	cd services/financial && rebar3 ct
	cd services/financial && rebar3 dialyzer

# Excluídos também ficam protegidos do --delete no destino
sync:
	rsync -az --delete --mkpath \
		--include='*.env.example' --exclude='*.env' --exclude='.env.*' \
		--exclude=.git --exclude='.#*' --exclude=/docs/ --exclude=node_modules/ \
		--exclude=.next/ --exclude=.expo/ --exclude=_build/ --exclude=dist/ \
		--exclude=coverage/ --exclude=test-results/ --exclude=playwright-report/ \
		--exclude='*.log' --exclude='*.tsbuildinfo' --exclude=/deploy/backups/ \
		./ $(REMOTE):$(REMOTE_DIR)/

# Uso: make remote [ALVO=web]
remote: sync
	ssh $(REMOTE) 'cd $(REMOTE_DIR) && make $(ALVO)'
