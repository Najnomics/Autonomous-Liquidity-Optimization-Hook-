SHELL := /usr/bin/env bash

.PHONY: bootstrap deploy-local deploy-sepolia deploy-reactive demo-local demo-sepolia test-contracts test-reactive build-frontend

bootstrap:
	./scripts/bootstrap.sh
	./scripts/verify-deps.sh

deploy-local:
	./scripts/deploy-local.sh

deploy-sepolia:
	./scripts/deploy-sepolia.sh

deploy-reactive:
	./reactive/scripts/deploy.sh

demo-local:
	./scripts/demo-local.sh

demo-sepolia:
	./scripts/demo-sepolia.sh

test-contracts:
	cd contracts && forge test

test-reactive:
	cd reactive && forge test

build-frontend:
	cd frontend && pnpm install && pnpm build
