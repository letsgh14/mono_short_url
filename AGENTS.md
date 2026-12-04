# Repository Guide

## Boundaries

- `api/` and `azure-deploy/` are independent projects. Keep changes scoped to one unless the task explicitly spans both, and run their commands from that project's directory.
- Root `docker-compose.yml` only includes `api/docker-compose.yml`; `docker compose up -d --build` starts the API plus Loki, Alloy, and Grafana, not Azure infrastructure.
- More detailed contracts live in `api/CLAUDE.md`, `api/.github/instructions/python.instructions.md`, `azure-deploy/CLAUDE.md`, and `azure-deploy/.github/instructions/terraform.instructions.md`. Keep mirrored instruction files synchronized when changing repository rules.

## API

- The app is a flat, non-package project: `main.py` owns FastAPI endpoints/lifespan, `config.py` owns cached `SHORT_URL_` settings, and `db.py` owns SQLite connections and schema setup.
- Setup and full CI-equivalent verification: `cd api && uv sync --locked && uv run python check.py`. The check order is Ruff lint, Ruff format check, then Pytest with branch coverage >=90%.
- Focused tests need coverage disabled or the global 90% threshold can make them fail: `uv run pytest --no-cov tests/test_main.py` or `uv run pytest --no-cov tests/test_main.py::test_create_and_redirect`. Run the full check before completion.
- Add dependencies with `uv add` (`uv add --dev` for development tools); never edit `uv.lock` manually or install with `pip`/`uv pip`.
- Do not read `.env`. Application configuration goes through `Settings`; tests that modify environment values must clear `get_settings()`'s cache.
- Use `TestClient` as a context manager: entering it runs the lifespan that creates the SQLite table. There are no migrations, so editing `SCHEMA` does not update an existing database.
- Preserve the existing database invariants: parameterized SQL, one `get_db` connection per request, `sqlite3.Row`, atomic click increment with `UPDATE ... RETURNING`, and collision retries using `secrets`.

## Azure Terraform

- `azure-deploy/` is one flat root module with local state and no unit tests. `terraform.tfstate` is intentionally tracked and updated by CD; do not treat it as an accidental generated file.
- Initialize before validation: `terraform init -backend=false -input=false`, then run `terraform fmt -check -recursive -diff && terraform validate`. With credentials available, finish with `terraform plan`.
- `python3 scripts/check.py` also checks Ruff and Terraform formatting, but silently skips missing tools and skips `terraform validate` until `.terraform/` exists; do not use it as proof of validation before `terraform init`.
- Credentials and target values come from `ARM_*`, `TF_VAR_resource_group_name`, and `TF_VAR_location`. Never read `~/.tf-training/` or credential files, and never print the environment.
- The resource group already exists: retain `data.azurerm_resource_group.main`, deploy into that group at `var.location`, and inherit its tags. The activity-log alert's `location = "global"` is the sole location exception.
- Preserve `resource_provider_registrations = "none"`; the training identity cannot register providers.
- Demo policy permits only one `Standard_B1s` VM per student. It rejects Firewall, Bastion, VPN/ExpressRoute Gateway, Application Gateway, NAT Gateway, AKS, Databricks, Synapse, Cosmos DB, Cognitive Services, and Front Door/CDN; a successful plan does not prove policy acceptance.
- `*.tf.disabled` files are intentionally ignored exercise examples. Enabling `vm.tf.disabled` also requires `~/.ssh/id_ed25519.pub` and counts against the one-VM limit.
- `terraform apply` and `terraform destroy` require explicit user approval and must never use `-auto-approve`. Do not run destructive state repair (`state rm/push`, `force-unlock`) or Azure account/policy/role/provider discovery commands.
