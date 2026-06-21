ENV ?= development
ENV_FILE := .env.$(ENV)
COMPOSE := docker compose --env-file $(ENV_FILE) -f docker/docker-compose.yml

.PHONY: infra up down stop logs ps clean build frontend-install backend-restore validate

infra:
	$(COMPOSE) up -d

up:
	$(COMPOSE) --profile apps up -d --build

down:
	$(COMPOSE) --profile apps down

stop:
	$(COMPOSE) stop

logs:
	$(COMPOSE) --profile apps logs -f

ps:
	$(COMPOSE) --profile apps ps

clean:
	$(COMPOSE) --profile apps down -v

build:
	$(COMPOSE) --profile apps build

validate:
	$(COMPOSE) --profile apps config -q && echo "compose OK ($(ENV_FILE))"

frontend-install:
	cd frontend && npm install

backend-restore:
	cd backend && dotnet restore
