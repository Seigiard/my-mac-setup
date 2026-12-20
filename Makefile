.PHONY: help test-python test-ubuntu test-ubuntu-herdr test-local edit-secrets reencrypt-secrets edit-agent-secrets reencrypt-agent-secrets test-suite test-docker test-templates test-pi-agents-local test-agents-local-opencode test-pi-brew-auto-update test-agent-hooks-core test-agent-hooks-opencode test-agent-hooks-pi test-my-status-limits test-my-spaces-metrics test-my-spaces-origins test-my-spaces-tree test-my-agents-attention lint clean build-docker shell-ubuntu test-keep-awake-mod

.PHONY: lint-yaml lint-shell lint-secrets lint-secrets-staged lint-actions lint-typos lint-python format-python install-git-hooks test-my-new-agent-palette test-my-agent-remove

help:
	@echo "Chezmoi Dotfiles - Available commands:"
	@echo ""
	@echo "  make test-python      Run general Python contract tests"
	@echo "  make backup-tinycast  Review and save local Tinycast changes on macOS"
	@echo "  make restore-tinycast  Repair Tinycast commands on macOS"
	@echo "  make test-ubuntu      Run tests in Ubuntu Docker container"
	@echo "  make test-ubuntu-herdr  Run Ubuntu Docker tests through the checkout herdr-run"
	@echo "  make test-suite       Run the post-apply suite in parallel (host-safe files)"
	@echo "  make test-templates   Run template tests in Docker (may rebuild images)"
	@echo "  make test-pi-agents-local  Run focused Pi local-instructions extension tests"
	@echo "  make test-agents-local-opencode  Run focused opencode local-instructions plugin tests"
	@echo "  make test-pi-brew-auto-update  Run focused Pi brew auto-update extension tests"
	@echo "  make test-agent-hooks-core  Run focused agent-hooks dispatch core tests"
	@echo "  make test-agent-hooks-opencode  Run focused agent-hooks opencode adapter tests"
	@echo "  make test-agent-hooks-pi  Run focused agent-hooks Pi adapter tests"
	@echo "  make test-my-status-limits  Run focused my-status account limits tests"
	@echo "  make test-my-spaces-metrics  Run focused my-spaces machine metrics tests"
	@echo "  make test-my-spaces-origins  Run focused my-spaces repository origins tests"
	@echo "  make test-my-agents-attention  Run focused my-agents attention tests"
	@echo "  make test-my-spaces-tree       Run focused sidebar tree tests"
	@echo "  make test-my-new-agent-palette  Run focused new agent palette tests"
	@echo "  make test-my-agent-remove  Run focused agent removal tests"
	@echo "  make test-keep-awake-mod  Run focused Herdr app keep-awake mod tests"
	@echo "  make test-local       Diff checkout source against current home (dry-run)"
	@echo "  make edit-secrets     Edit the age-encrypted machine secrets in this checkout"
	@echo "  make reencrypt-secrets  Re-encrypt the machine secrets for the current recipients"
	@echo "  make edit-agent-secrets  Edit the age-encrypted secrets of the agents VM"
	@echo "  make reencrypt-agent-secrets  Re-encrypt the agents VM secrets for every enrolled role"
	@echo "  make test-docker      Build and run full Docker test suite"
	@echo "  make lint             Run every static check"
	@echo "  make lint-secrets     Scan the commit history for secrets"
	@echo "  make lint-actions     Lint the GitHub Actions workflows"
	@echo "  make lint-typos       Spell-check source and docs"
	@echo "  make lint-format      Check JavaScript and TypeScript formatting"
	@echo "  make format           Format JavaScript and TypeScript"
	@echo "  make lint-python      Lint Python and check its formatting with Ruff"
	@echo "  make format-python    Apply Ruff fixes and formatting"
	@echo "  make lint-yaml        Check YAML files and Markdown frontmatter"
	@echo "  make lint-shell       Run shellcheck and shell assertion checks"
	@echo "  make install-git-hooks  Enable pre-commit and pre-push checks in this clone"
	@echo "  make shell-ubuntu     Open interactive shell in Ubuntu container"
	@echo "  make build-docker     Build Docker image without running tests"
	@echo "  make clean            Remove Docker containers and images"

.PHONY: backup-tinycast restore-tinycast
backup-tinycast:
	@test "$$(uname -s)" = Darwin
	@defaults read com.abueammar.tinycast settingsFileEnabled | grep -qx 1 || { echo 'Enable Sync settings file in Tinycast first.'; exit 1; }
	@test -f "$$HOME/.config/tinycast/settings.json" || { echo 'No local Tinycast settings found.'; exit 1; }
	@chezmoi --source "$(CURDIR)/home" diff --reverse "$$HOME/.config/tinycast/settings.json"
	@chezmoi --source "$(CURDIR)/home" re-add --interactive "$$HOME/.config/tinycast/settings.json"

restore-tinycast:
	@test "$$(uname -s)" = Darwin
	@cmp -s home/private_dot_config/tinycast/settings.json "$$HOME/.config/tinycast/settings.json" || { echo 'Review local settings and run chezmoi apply first.'; exit 1; }
	source_dir="$(CURDIR)/home" bash home/.chezmoitemplates/tinycast/restore.sh

test-python:
	python3 -m unittest discover -s tests -p 'test_*.py'

build-docker:
	docker compose -f docker/docker-compose.yml build

test-ubuntu: test-python build-docker
	docker compose -f docker/docker-compose.yml run --rm test-ubuntu

test-ubuntu-herdr:
	home/dot_local/bin/executable_herdr-run test-ubuntu-$(notdir $(CURDIR)) --cwd "$(CURDIR)" --wait -- make test-ubuntu

test-templates: test-python build-docker
	docker compose -f docker/docker-compose.yml run --rm -T test-ubuntu \
		'set -e && (cd /home/testuser/dotfiles && cp -r . /home/testuser/.local/share/chezmoi/) && \
		tests/helpers/chezmoi-unattended --profile full-fixture -- init --source=/home/testuser/.local/share/chezmoi --promptString name="Test User" --promptString email="test@example.com" && \
		tests/lib/bashunit -j 8 tests/bashunit/templates_test.sh'

test-pi-agents-local:
	bun test tests/pi-agents-local-extension.test.ts

test-agents-local-opencode:
	bun test tests/agents-local-opencode-plugin.test.ts

# Checkout-side runner for the suite; smoke test 1056 owns the deployed run.
test-pi-brew-auto-update:
	bun test tests/pi-brew-auto-update.test.ts

test-agent-hooks-core:
	bun test tests/agent-hooks-core.test.ts

test-agent-hooks-opencode:
	bun test tests/agent-hooks-opencode-adapter.test.ts

test-agent-hooks-pi:
	bun test tests/agent-hooks-pi-adapter.test.ts

test-my-status-limits:
	bun test tests/herdr-my-status-limits.test.ts

test-my-spaces-metrics:
	bun test tests/herdr-my-spaces-metrics.test.ts

test-my-spaces-origins:
	bun test tests/herdr-my-spaces-origins.test.ts

test-my-agents-attention:
	bun test tests/herdr-my-agents-attention.test.ts

test-my-spaces-tree:
	bun test tests/herdr-my-spaces-tree.test.ts

test-my-new-agent-palette:
	bun test tests/herdr-my-new-agent-palette.test.ts

test-my-agent-remove:
	bun test tests/herdr-my-agent-remove.test.ts

test-my-worktree-setup:
	bun test tests/herdr-my-worktree-setup.test.ts

test-keep-awake-mod:
	bun test tests/herdr-keep-awake-mod.test.ts

shell-ubuntu: build-docker
	docker compose -f docker/docker-compose.yml run --rm ubuntu /bin/zsh

test-local:
	@MMS_CHEZMOI_UNATTENDED=1 tests/helpers/chezmoi-unattended --profile host-partial -- diff --source=./home

# Decrypts the machine secrets from THIS checkout into $$EDITOR and re-encrypts
# them on save, so the commit lands here rather than in chezmoi's own clone.
# Uses the host config for the identity and recipients. See docs/machine-secrets.md.
edit-secrets:
	chezmoi edit --source=./home ~/.config/secrets/api-keys.yaml

# Re-encrypts the machine secrets for the recipients in the host config. Run it
# after `chezmoi init` picked up an enrollment or a revocation in machines.yaml.
SECRETS_SOURCE := home/private_dot_config/secrets/encrypted_private_api-keys.yaml.age
reencrypt-secrets:
	@tmp=$$(mktemp "$(SECRETS_SOURCE).XXXXXX") && \
	  chezmoi decrypt "$(SECRETS_SOURCE)" | chezmoi encrypt > "$$tmp" && \
	  mv -f "$$tmp" "$(SECRETS_SOURCE)" && \
	  echo "re-encrypted $(SECRETS_SOURCE)"

# The agents VM reads its own secrets file (ADR-0027). Its recipients are every
# enrolled role in machines.yaml: the VM reads it, the laptops edit it. The
# host chezmoi config cannot encrypt it, because a laptop's recipient list
# leaves the VM out on purpose, so these targets call age with the recipients
# taken from machines.yaml. The plaintext exists only in a private temporary
# directory that is removed on exit.
AGENT_SECRETS_SOURCE := home/private_dot_config/secrets/encrypted_private_agents-api-keys.yaml.age
AGE_IDENTITY ?= $(HOME)/.config/chezmoi/key.txt
agent_secrets_recipients = $$(sed -n 's/^ *age_recipient: *\(age1[a-z0-9]*\) *$$/-r \1/p' home/.chezmoidata/machines.yaml)
edit-agent-secrets:
	@tmp=$$(mktemp -d) && trap 'rm -rf "$$tmp"' EXIT && \
	  age -d -i "$(AGE_IDENTITY)" -o "$$tmp/agents-api-keys.yaml" "$(AGENT_SECRETS_SOURCE)" && \
	  $${EDITOR:-vi} "$$tmp/agents-api-keys.yaml" && \
	  age -e -a $(agent_secrets_recipients) -o "$$tmp/encrypted.age" "$$tmp/agents-api-keys.yaml" && \
	  mv -f "$$tmp/encrypted.age" "$(AGENT_SECRETS_SOURCE)" && \
	  echo "re-encrypted $(AGENT_SECRETS_SOURCE)"

reencrypt-agent-secrets:
	@tmp=$$(mktemp -d) && trap 'rm -rf "$$tmp"' EXIT && \
	  age -d -i "$(AGE_IDENTITY)" -o "$$tmp/agents-api-keys.yaml" "$(AGENT_SECRETS_SOURCE)" && \
	  age -e -a $(agent_secrets_recipients) -o "$$tmp/encrypted.age" "$$tmp/agents-api-keys.yaml" && \
	  mv -f "$$tmp/encrypted.age" "$(AGENT_SECRETS_SOURCE)" && \
	  echo "re-encrypted $(AGENT_SECRETS_SOURCE)"

# This host-safe target excludes tests/bashunit/idempotent_test.sh and applies
# nothing. It reports on the already-applied $$HOME, not the working checkout.
test-suite:
	@echo "NOTE: tests/bashunit/idempotent_test.sh remains excluded behind its disposable-home guard."
	@echo "NOTE: asserts against the ALREADY-APPLIED ~/ , not this checkout."
	tests/run-post-apply.sh host-safe

test-docker: test-python build-docker
	@echo "=== Running Ubuntu tests ==="
	docker compose -f docker/docker-compose.yml run --rm test-full

lint-yaml:
	npm run lint:yaml

# hk registers its hooks in this clone's git config, which every linked
# worktree shares. The loop removes the hook scripts Lefthook left behind, so
# a clone that used it does not run both. The `test -f hk.pkl` prefix lets a
# branch that predates hk.pkl commit: without it the hook fails there, because
# that branch has no mise.toml to resolve hk from.
install-git-hooks:
	@hooks="$$(git rev-parse --git-path hooks)"; \
	for hook in pre-commit pre-push prepare-commit-msg; do \
		if grep -qs lefthook "$$hooks/$$hook"; then rm "$$hooks/$$hook"; fi; \
	done
	mise exec -- hk install --mise
	@for hook in pre-commit pre-push; do \
		cmd="$$(git config --local hook.hk-$$hook.command)"; \
		if [ -n "$$cmd" ]; then \
			git config --local hook.hk-$$hook.command "test -f hk.pkl || exit 0; $$cmd"; \
		fi; \
	done

# tests/bashunit/*_test.sh: converted test bodies; shellcheck them when the
# vocabulary is nativized.
lint: lint-anti-slop lint-format lint-dead-code lint-yaml lint-shell lint-secrets lint-actions lint-typos lint-python

# betterleaks, jactionlint, typos and ruff are pinned in mise.toml.

# Scans every commit reachable from HEAD, so a secret that was added and then
# removed still fails. .betterleaksignore lists the findings already published.
lint-secrets:
	mise exec -- betterleaks git --no-banner --redact .

# The pre-commit form: only what is staged, before it becomes a commit.
lint-secrets-staged:
	mise exec -- betterleaks git --pre-commit --staged --no-banner --redact .

lint-actions:
	mise exec -- jactionlint

lint-typos:
	mise exec -- typos

# Rules and the formatter in check mode; `make format-python` rewrites.
lint-python:
	mise exec -- ruff check
	mise exec -- ruff format --check

format-python:
	mise exec -- ruff check --fix
	mise exec -- ruff format

# shellcheck is called by name so a test can stand a stub in front of it on
# PATH. mise.toml pins its version: the mise shims and the CI mise step put
# that build first.
lint-shell:
	@echo "=== Running shellcheck ==="
	find . -name "*.sh" -type f -not -path "./.git/*" -not -path "./.worktrees/*" -not -path "*/node_modules/*" -not -path "./.context/*" -not -path "./.claude/worktrees/*" -not -path "./tests/bashunit/*_test.sh" | xargs shellcheck --severity=warning
	find home -name "run_*" -type f 2>/dev/null | xargs shellcheck --severity=warning
	find home -name "executable_*" -type f -not -name "*.py" 2>/dev/null | xargs shellcheck --severity=warning
	shellcheck --severity=warning tests/helpers/chezmoi-unattended
	python3 scripts/check_bats_assertions.py tests

.PHONY: lint-anti-slop
lint-anti-slop:
	npm run lint:anti-slop

# JavaScript and TypeScript formatting (oxfmt), over the files oxlint owns.
# `make format` rewrites, then lets oxlint add the blank lines its spacing
# rule wants around statements the formatter spread over several lines.
.PHONY: lint-format format
lint-format:
	npm run lint:format

format:
	npm run format

.PHONY: lint-dead-code
lint-dead-code:
	npm run lint:dead-code

clean:
	docker compose -f docker/docker-compose.yml down --rmi local --volumes --remove-orphans 2>/dev/null || true
	docker image prune -f
