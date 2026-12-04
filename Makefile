.PHONY: test lint fmt validate

LUA := lua plugin tests/scope_spec.lua
STYLUA ?= stylua

test:
	XDG_STATE_HOME="$$(mktemp -d)" nvim --clean -l tests/scope_spec.lua
	tests/ytta-porter.test.sh
	tests/integration.sh

lint:
	shellcheck -x --severity=warning bin/ytta-porter ytta-porter.tmux tests/integration.sh tests/ytta-porter.test.sh
	$(STYLUA) --check $(LUA)
	luacheck $(LUA)

fmt:
	$(STYLUA) $(LUA)

validate:
	claude plugin validate .
