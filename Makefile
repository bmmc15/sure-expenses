SHELL := /bin/bash

.DEFAULT_GOAL := help

COMPOSE ?= docker compose
COMPOSE_FILE ?= compose.yml
AI_COMPOSE_FILE ?= compose.ai.yml
DB_NAME ?= sure_production
DB_USER ?= sure_user

.PHONY: help init check-compose check-ai up down restart logs ps pull update \
	shell worker-shell db-shell rails console migrate setup-db \
	ai-up ai-down ai-logs

help: ## Show available commands
	@grep -E '^[a-zA-Z_-]+:.*## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "\033[36m%-14s\033[0m %s\n", $$1, $$2}'

init: ## Create local compose files from examples
	@test -f $(COMPOSE_FILE) || cp compose.example.yml $(COMPOSE_FILE)
	@if [ ! -f .env ]; then \
		cp .env.example .env; \
		SECRET_KEY_BASE="$$(openssl rand -hex 64 2>/dev/null || head -c 64 /dev/urandom | od -An -tx1 | tr -d ' \n')"; \
		POSTGRES_PASSWORD="$$(openssl rand -base64 32 2>/dev/null | tr -d '\n' || head -c 48 /dev/urandom | base64 | tr -d '\n')"; \
		sed -i.bak "s/^SECRET_KEY_BASE=.*/SECRET_KEY_BASE=$$SECRET_KEY_BASE/" .env; \
		sed -i.bak "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$$POSTGRES_PASSWORD/" .env; \
		rm -f .env.bak; \
	fi
	@test -f $(AI_COMPOSE_FILE) || cp compose.example.ai.yml $(AI_COMPOSE_FILE)
	@test -f pipelock.yaml || cp pipelock.example.yaml pipelock.yaml
	@echo "Initialized compose files and generated secure SECRET_KEY_BASE / POSTGRES_PASSWORD in .env if it was missing."

check-compose:
	@test -f $(COMPOSE_FILE) || (echo "Missing $(COMPOSE_FILE). Run 'make init' first." && exit 1)

check-ai:
	@test -f $(AI_COMPOSE_FILE) || (echo "Missing $(AI_COMPOSE_FILE). Run 'make init' first." && exit 1)

up: check-compose ## Start the app stack
	$(COMPOSE) -f $(COMPOSE_FILE) up -d

down: check-compose ## Stop the app stack
	$(COMPOSE) -f $(COMPOSE_FILE) down

restart: check-compose ## Restart the app stack
	$(COMPOSE) -f $(COMPOSE_FILE) restart

logs: check-compose ## Tail app logs
	$(COMPOSE) -f $(COMPOSE_FILE) logs -f

ps: check-compose ## Show running services
	$(COMPOSE) -f $(COMPOSE_FILE) ps

pull: check-compose ## Pull latest images
	$(COMPOSE) -f $(COMPOSE_FILE) pull

update: check-compose ## Pull and restart web/worker services
	$(COMPOSE) -f $(COMPOSE_FILE) pull
	$(COMPOSE) -f $(COMPOSE_FILE) up -d web worker

shell: check-compose ## Open a shell in the web container
	$(COMPOSE) -f $(COMPOSE_FILE) exec web bash

worker-shell: check-compose ## Open a shell in the worker container
	$(COMPOSE) -f $(COMPOSE_FILE) exec worker bash

db-shell: check-compose ## Open a PostgreSQL shell
	$(COMPOSE) -f $(COMPOSE_FILE) exec db psql -U $(DB_USER) -d $(DB_NAME)

rails: check-compose ## Run a Rails command: make rails cmd="db:migrate"
	$(COMPOSE) -f $(COMPOSE_FILE) exec web ./bin/rails $(cmd)

console: check-compose ## Open a Rails console
	$(COMPOSE) -f $(COMPOSE_FILE) exec web ./bin/rails console

migrate: check-compose ## Run database migrations
	$(COMPOSE) -f $(COMPOSE_FILE) exec web ./bin/rails db:migrate

setup-db: check-compose ## Prepare the database
	$(COMPOSE) -f $(COMPOSE_FILE) exec web ./bin/rails db:prepare

ai-up: check-ai ## Start the AI compose stack
	$(COMPOSE) -f $(AI_COMPOSE_FILE) up -d

ai-down: check-ai ## Stop the AI compose stack
	$(COMPOSE) -f $(AI_COMPOSE_FILE) down

ai-logs: check-ai ## Tail AI stack logs
	$(COMPOSE) -f $(AI_COMPOSE_FILE) logs -f
