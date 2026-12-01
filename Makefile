.PHONY: test lint

test:
	nvim --clean -l tests/scope_spec.lua
	tests/porter.test.sh
	tests/integration.sh

lint:
	shellcheck -x --severity=warning bin/porter porter.tmux tests/integration.sh tests/porter.test.sh
	claude plugin validate .
