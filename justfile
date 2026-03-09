set shell := ["bash", "-cu"]

default:
	@just --list

# Ensure Foundry test dependency is available.
install-deps:
	@if [ -d lib/forge-std ]; then \
		echo "forge-std already present"; \
	else \
		forge install --no-git foundry-rs/forge-std; \
	fi

build: install-deps
	forge build --sizes

format:
	forge fmt

format-check:
	forge fmt --check

test: install-deps
	forge test

test-verbose: install-deps
	forge test -vvv

coverage: install-deps
	forge coverage

clean:
	forge clean

# Emulates GitHub Foundry CI workflow locally.
ci-test: install-deps
	forge fmt --check
	forge build --sizes
	forge test -vvv
