.PHONY: test lint validate

test:
	XDG_STATE_HOME="$$(mktemp -d)" nvim --clean -l tests/scope_spec.lua
	tests/ytta-porter.test.sh
	tests/integration.sh

lint:
	shellcheck -x --severity=warning bin/ytta-porter ytta-porter.tmux tests/integration.sh tests/ytta-porter.test.sh

validate:
	claude plugin validate .
