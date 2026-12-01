.PHONY: test lint

test:
	nvim --clean -l tests/scope_spec.lua
	tests/integration.sh

lint:
	shellcheck -x --severity=warning bin/porter porter.tmux tests/integration.sh
	claude plugin validate .
