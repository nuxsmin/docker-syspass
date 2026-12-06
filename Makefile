.DEFAULT_GOAL := help
.PHONY: help build config up down logs cli lint docs smoke integration security audit

help:
	@printf '%s\n' 'build       Build the pinned production image' \
		'config      Validate bundled and external Compose models' \
		'up          Start the bundled deployment' \
		'down        Remove deployment containers, retaining named volumes' \
		'logs        Follow service logs' \
		'cli         Run sysPass CLI (ARGS=list by default)' \
		'lint        Run static packaging and documentation checks' \
		'docs        Check local Markdown links and coverage inventory' \
		'smoke       Test an isolated deployment and remove its fixtures' \
		'integration Run isolated backup, restore and Caddy integration' \
		'security    Scan the locally built image using Trivy' \
		'audit       Audit the pinned production Composer lockfile'

build:
	./scripts/build.sh

config:
	docker compose config --quiet
	docker compose -f compose.yaml config --quiet

up:
	docker compose up --wait

down:
	docker compose down

logs:
	docker compose logs --follow --tail=100

ARGS ?= list
cli:
	docker compose exec app php cli.php $(ARGS)

lint: config docs
	./scripts/lint.sh
	./tests/static.sh

docs:
	python3 scripts/check-docs.py

smoke:
	./tests/smoke.sh

TEST_CADDY ?= 1
integration:
	TEST_RESTORE=1 TEST_CADDY=$(TEST_CADDY) ./tests/smoke.sh

security:
	mkdir -p artifacts
	./scripts/scan-image.sh "$${SYSPASS_IMAGE:-syspass-local:dev}" artifacts/image-scan.json

audit:
	./scripts/audit.sh
