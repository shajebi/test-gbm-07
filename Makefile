.PHONY: dev build db-up db-down db-migrate db-studio test test-e2e lint format type-check install

install:
	npm install

dev:
	npm run dev

build:
	npm run build

db-up:
	docker compose up -d
	@echo "Waiting for Postgres to be ready..."
	@until docker compose exec db pg_isready -U vanguard -d vanguard > /dev/null 2>&1; do sleep 1; done
	@echo "Postgres is ready."

db-down:
	docker compose down

db-migrate:
	npm run db:migrate

db-studio:
	npm run db:studio

test:
	npm run test

test-e2e:
	npm run test:e2e

lint:
	npm run lint

type-check:
	npm run type-check

format:
	npx prettier --write .

setup: install db-up db-migrate
	@echo "Setup complete. Run 'make dev' to start."
