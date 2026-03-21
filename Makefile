SHELL := /bin/bash

.DEFAULT_GOAL := help

COMPOSE ?= docker compose
COMPOSE_FILE ?= compose.yml
AI_COMPOSE_FILE ?= compose.ai.yml
PIPELOCK_CONFIG_FILE ?= pipelock.yaml
ENV ?= development
SUPPORTED_ENVS := development staging production
PROJECT_NAME ?= sure-$(ENV)
ENV_FILE ?= .env.$(ENV)

PORT ?= $(if $(filter production,$(ENV)),3000,$(if $(filter staging,$(ENV)),3001,3002))
POSTGRES_DB ?= $(if $(filter production,$(ENV)),sure_production,$(if $(filter staging,$(ENV)),sure_staging,sure_development))
MCP_PROXY_PORT ?= $(if $(filter production,$(ENV)),8889,$(if $(filter staging,$(ENV)),8890,8891))
OLLAMA_PORT ?= $(if $(filter production,$(ENV)),11434,$(if $(filter staging,$(ENV)),11435,11436))
OLLAMA_WEBUI_PORT ?= $(if $(filter production,$(ENV)),8080,$(if $(filter staging,$(ENV)),8081,8082))
WEB_BIND_HOST ?= $(if $(filter development,$(ENV)),0.0.0.0,127.0.0.1)
MCP_PROXY_BIND_HOST ?= $(if $(filter development,$(ENV)),0.0.0.0,127.0.0.1)
BACKUP_DIR ?= /opt/sure-data/$(ENV)/backups
SURE_IMAGE ?= ghcr.io/we-promise/sure:stable
POSTGRES_IMAGE ?= postgres:16
REDIS_IMAGE ?= redis:7
PIPELOCK_IMAGE ?= ghcr.io/luckypipewrench/pipelock:latest
OLLAMA_IMAGE ?= docker.io/ollama/ollama:latest
OPEN_WEBUI_IMAGE ?= ghcr.io/open-webui/open-webui

DOCKER_ARGS := --env-file $(ENV_FILE) -p $(PROJECT_NAME)
APP_COMPOSE := $(COMPOSE) $(DOCKER_ARGS) -f $(COMPOSE_FILE)
AI_COMPOSE := $(COMPOSE) $(DOCKER_ARGS) -f $(AI_COMPOSE_FILE)

.PHONY: help init init-env check-env check-compose check-ai check-env-file \
	sync-env \
	up down destroy restart logs ps pull update shell worker-shell db-shell \
	all-down down-all all-ai-down ai-down-all all-stop stop-all \
	rails console migrate setup-db deploy validate backup back-up ai-up ai-down ai-destroy ai-logs ai-validate \
	dev-init dev-up dev-down dev-destroy dev-logs dev-shell dev-db-shell dev-ai-up dev-ai-down dev-ai-destroy dev-deploy dev-validate dev-ai-validate dev-backup dev-back-up \
	staging-init staging-up staging-down staging-destroy staging-logs staging-shell staging-db-shell staging-ai-up staging-ai-down staging-ai-destroy staging-deploy staging-validate staging-ai-validate staging-backup staging-back-up \
	prod-init prod-up prod-down prod-destroy prod-logs prod-shell prod-db-shell prod-ai-up prod-ai-down prod-ai-destroy prod-deploy prod-validate prod-ai-validate prod-backup prod-back-up

help: ## Show available commands
	@grep -E '^[a-zA-Z_-]+:.*## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "\033[36m%-14s\033[0m %s\n", $$1, $$2}'

init: ## Create compose files plus .env.development/.env.staging/.env.production
	@test -f $(COMPOSE_FILE) || cp compose.example.yml $(COMPOSE_FILE)
	@test -f $(AI_COMPOSE_FILE) || cp compose.example.ai.yml $(AI_COMPOSE_FILE)
	@test -f $(PIPELOCK_CONFIG_FILE) || cp pipelock.example.yaml $(PIPELOCK_CONFIG_FILE)
	@$(MAKE) init-env ENV=development
	@$(MAKE) init-env ENV=staging
	@$(MAKE) init-env ENV=production
	@echo "Initialized compose files, $(PIPELOCK_CONFIG_FILE), and environment files for development, staging, and production."

init-env: check-env ## Create one environment file: make init-env ENV=staging
	@if [ ! -f $(ENV_FILE) ]; then \
		cp .env.example $(ENV_FILE); \
		secret_key_base="$$(openssl rand -hex 64 2>/dev/null || head -c 64 /dev/urandom | od -An -tx1 | tr -d ' \n')"; \
		postgres_password="$$(openssl rand -hex 32 2>/dev/null || head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"; \
		open_webui_secret="$$(openssl rand -hex 32 2>/dev/null || head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"; \
		sed -i.bak \
			-e "s/^SECRET_KEY_BASE=.*/SECRET_KEY_BASE=$$secret_key_base/" \
			-e "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$$postgres_password/" \
			-e "s/^OLLAMA_WEBUI_SECRET_KEY=.*/OLLAMA_WEBUI_SECRET_KEY=$$open_webui_secret/" \
			$(ENV_FILE); \
		rm -f $(ENV_FILE).bak; \
		echo "Created $(ENV_FILE)"; \
	else \
		echo "$(ENV_FILE) already exists"; \
	fi
	@$(MAKE) sync-env ENV=$(ENV)

sync-env: check-env-file ## Sync deployment defaults into one environment file
	@set -e; \
	upsert() { \
		key="$$1"; \
		value="$$2"; \
		if grep -q "^$${key}=" "$(ENV_FILE)"; then \
			sed -i.bak "s|^$${key}=.*|$${key}=$${value}|" "$(ENV_FILE)"; \
		else \
			printf "\n%s=%s\n" "$${key}" "$${value}" >> "$(ENV_FILE)"; \
		fi; \
		rm -f "$(ENV_FILE).bak"; \
	}; \
	upsert PORT "$(PORT)"; \
	upsert WEB_BIND_HOST "$(WEB_BIND_HOST)"; \
	upsert POSTGRES_DB "$(POSTGRES_DB)"; \
	upsert MCP_PROXY_PORT "$(MCP_PROXY_PORT)"; \
	upsert MCP_PROXY_BIND_HOST "$(MCP_PROXY_BIND_HOST)"; \
	upsert OLLAMA_PORT "$(OLLAMA_PORT)"; \
	upsert OLLAMA_WEBUI_PORT "$(OLLAMA_WEBUI_PORT)"; \
	upsert BACKUP_DIR "$(BACKUP_DIR)"; \
	upsert PIPELOCK_CONFIG_FILE "$(PIPELOCK_CONFIG_FILE)"; \
	upsert SURE_IMAGE "$(SURE_IMAGE)"; \
	upsert POSTGRES_IMAGE "$(POSTGRES_IMAGE)"; \
	upsert REDIS_IMAGE "$(REDIS_IMAGE)"; \
	upsert PIPELOCK_IMAGE "$(PIPELOCK_IMAGE)"; \
	upsert OLLAMA_IMAGE "$(OLLAMA_IMAGE)"; \
	upsert OPEN_WEBUI_IMAGE "$(OPEN_WEBUI_IMAGE)"

check-env:
	@if [[ ! " $(SUPPORTED_ENVS) " =~ " $(ENV) " ]]; then \
		echo "Unsupported ENV='$(ENV)'. Use one of: $(SUPPORTED_ENVS)"; \
		exit 1; \
	fi

check-env-file: check-env
	@test -f $(ENV_FILE) || (echo "Missing $(ENV_FILE). Run 'make init' or 'make init-env ENV=$(ENV)' first." && exit 1)

check-compose: check-env-file
	@test -f $(COMPOSE_FILE) || (echo "Missing $(COMPOSE_FILE). Run 'make init' first." && exit 1)

check-ai: check-env-file
	@test -f $(AI_COMPOSE_FILE) || (echo "Missing $(AI_COMPOSE_FILE). Run 'make init' first." && exit 1)

up: check-compose ## Start one environment: make up ENV=staging
	$(APP_COMPOSE) up -d

down: check-compose ## Safely stop one environment without removing containers or volumes
	$(APP_COMPOSE) stop

all-down: ## Safely stop development, staging, and production app stacks
	@$(MAKE) down ENV=development
	@$(MAKE) down ENV=staging
	@$(MAKE) down ENV=production

down-all: all-down ## Alias for all-down

destroy: check-compose ## Remove one environment's containers and network but keep volumes/data
	$(APP_COMPOSE) down

restart: check-compose ## Restart one environment
	$(APP_COMPOSE) restart

logs: check-compose ## Tail logs for one environment
	$(APP_COMPOSE) logs -f

ps: check-compose ## Show running services for one environment
	$(APP_COMPOSE) ps

pull: check-compose ## Pull latest images for one environment
	$(APP_COMPOSE) pull

update: check-compose ## Pull and restart web/worker services for one environment
	$(APP_COMPOSE) pull
	$(APP_COMPOSE) up -d web worker

deploy: check-compose ## Pull images, run db:prepare, and roll out web/worker for one environment
	@if grep -q '^SURE_IMAGE=sure-expenses:main$$' "$(ENV_FILE)"; then \
		echo "SURE_IMAGE is sure-expenses:main in $(ENV_FILE) → syncing origin/main and building local image"; \
		git fetch origin main; \
		git checkout main; \
		git pull --ff-only origin main; \
		docker build -t sure-expenses:main .; \
	else \
		$(APP_COMPOSE) pull web worker; \
	fi
	$(APP_COMPOSE) up -d db redis
	$(APP_COMPOSE) run --rm --no-deps web ./bin/rails db:prepare
	$(APP_COMPOSE) up -d web worker

validate: check-compose ## Render the current environment's compose config
	$(APP_COMPOSE) config

backup: check-compose ## Create a timestamped PostgreSQL dump in BACKUP_DIR for one environment
	@mkdir -p "$(BACKUP_DIR)"
	@db_was_running="$$(docker ps --filter label=com.docker.compose.project=$(PROJECT_NAME) --filter label=com.docker.compose.service=db -q)"; \
	ts="$$(date +%Y%m%d_%H%M%S)"; \
	file="$(BACKUP_DIR)/$(ENV)_db_$$ts.dump"; \
	$(APP_COMPOSE) up -d db >/dev/null; \
	$(APP_COMPOSE) exec -T db sh -lc 'pg_dump -Fc -U "$$POSTGRES_USER" "$$POSTGRES_DB"' > "$$file"; \
	ln -sfn "$$(basename "$$file")" "$(BACKUP_DIR)/latest.dump"; \
	if [ -z "$$db_was_running" ]; then \
		$(APP_COMPOSE) stop db >/dev/null; \
	fi; \
	echo "Created backup: $$file"

back-up: backup ## Alias for backup

shell: check-compose ## Open a shell in the web container for one environment
	$(APP_COMPOSE) exec web bash

worker-shell: check-compose ## Open a shell in the worker container for one environment
	$(APP_COMPOSE) exec worker bash

db-shell: check-compose ## Open a PostgreSQL shell for one environment
	$(APP_COMPOSE) exec db bash -lc 'psql -U "$$POSTGRES_USER" -d "$$POSTGRES_DB"'

rails: check-compose ## Run a Rails command: make rails ENV=staging cmd="db:migrate"
	$(APP_COMPOSE) exec web ./bin/rails $(cmd)

console: check-compose ## Open a Rails console for one environment
	$(APP_COMPOSE) exec web ./bin/rails console

migrate: check-compose ## Run database migrations for one environment
	$(APP_COMPOSE) exec web ./bin/rails db:migrate

setup-db: check-compose ## Prepare the database for one environment
	$(APP_COMPOSE) exec web ./bin/rails db:prepare

ai-up: check-ai ## Start the AI stack for one environment
	$(AI_COMPOSE) up -d

ai-down: check-ai ## Safely stop the AI stack without removing containers or volumes
	$(AI_COMPOSE) stop

all-ai-down: ## Safely stop development, staging, and production AI stacks
	@$(MAKE) ai-down ENV=development
	@$(MAKE) ai-down ENV=staging
	@$(MAKE) ai-down ENV=production

ai-down-all: all-ai-down ## Alias for all-ai-down

all-stop: ## Safely stop app and AI stacks for all environments
	@$(MAKE) all-down
	@$(MAKE) all-ai-down

stop-all: all-stop ## Alias for all-stop

ai-destroy: check-ai ## Remove the AI stack's containers and network but keep volumes/data
	$(AI_COMPOSE) down

ai-logs: check-ai ## Tail AI stack logs for one environment
	$(AI_COMPOSE) logs -f

ai-validate: check-ai ## Render the current environment's AI compose config
	$(AI_COMPOSE) config

dev-init: ## Create .env.development
	@$(MAKE) init-env ENV=development

dev-up: ## Start the development stack
	@$(MAKE) up ENV=development

dev-down: ## Stop the development stack
	@$(MAKE) down ENV=development

dev-destroy: ## Remove development containers and network but keep volumes/data
	@$(MAKE) destroy ENV=development

dev-logs: ## Tail development logs
	@$(MAKE) logs ENV=development

dev-shell: ## Open a shell in the development web container
	@$(MAKE) shell ENV=development

dev-db-shell: ## Open the development database shell
	@$(MAKE) db-shell ENV=development

dev-ai-up: ## Start the development AI stack
	@$(MAKE) ai-up ENV=development

dev-ai-down: ## Stop the development AI stack
	@$(MAKE) ai-down ENV=development

dev-ai-destroy: ## Remove development AI containers and network but keep volumes/data
	@$(MAKE) ai-destroy ENV=development

dev-deploy: ## Deploy the development stack
	@$(MAKE) deploy ENV=development

dev-validate: ## Validate the development compose config
	@$(MAKE) validate ENV=development

dev-ai-validate: ## Validate the development AI compose config
	@$(MAKE) ai-validate ENV=development

dev-backup: ## Create a development database backup
	@$(MAKE) backup ENV=development

dev-back-up: dev-backup ## Alias for dev-backup

staging-init: ## Create .env.staging
	@$(MAKE) init-env ENV=staging

staging-up: ## Start the staging stack
	@$(MAKE) up ENV=staging

staging-down: ## Stop the staging stack
	@$(MAKE) down ENV=staging

staging-destroy: ## Remove staging containers and network but keep volumes/data
	@$(MAKE) destroy ENV=staging

staging-logs: ## Tail staging logs
	@$(MAKE) logs ENV=staging

staging-shell: ## Open a shell in the staging web container
	@$(MAKE) shell ENV=staging

staging-db-shell: ## Open the staging database shell
	@$(MAKE) db-shell ENV=staging

staging-ai-up: ## Start the staging AI stack
	@$(MAKE) ai-up ENV=staging

staging-ai-down: ## Stop the staging AI stack
	@$(MAKE) ai-down ENV=staging

staging-ai-destroy: ## Remove staging AI containers and network but keep volumes/data
	@$(MAKE) ai-destroy ENV=staging

staging-deploy: ## Deploy the staging stack
	@$(MAKE) deploy ENV=staging

staging-validate: ## Validate the staging compose config
	@$(MAKE) validate ENV=staging

staging-ai-validate: ## Validate the staging AI compose config
	@$(MAKE) ai-validate ENV=staging

staging-backup: ## Create a staging database backup
	@$(MAKE) backup ENV=staging

staging-back-up: staging-backup ## Alias for staging-backup

prod-init: ## Create .env.production
	@$(MAKE) init-env ENV=production

prod-up: ## Start the production stack
	@$(MAKE) up ENV=production

prod-down: ## Stop the production stack
	@$(MAKE) down ENV=production

prod-destroy: ## Remove production containers and network but keep volumes/data
	@$(MAKE) destroy ENV=production

prod-logs: ## Tail production logs
	@$(MAKE) logs ENV=production

prod-shell: ## Open a shell in the production web container
	@$(MAKE) shell ENV=production

prod-db-shell: ## Open the production database shell
	@$(MAKE) db-shell ENV=production

prod-ai-up: ## Start the production AI stack
	@$(MAKE) ai-up ENV=production

prod-ai-down: ## Stop the production AI stack
	@$(MAKE) ai-down ENV=production

prod-ai-destroy: ## Remove production AI containers and network but keep volumes/data
	@$(MAKE) ai-destroy ENV=production

prod-deploy: ## Deploy the production stack
	@$(MAKE) deploy ENV=production

prod-validate: ## Validate the production compose config
	@$(MAKE) validate ENV=production

prod-ai-validate: ## Validate the production AI compose config
	@$(MAKE) ai-validate ENV=production

prod-backup: ## Create a production database backup
	@$(MAKE) backup ENV=production

prod-back-up: prod-backup ## Alias for prod-backup
