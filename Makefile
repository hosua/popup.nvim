.PHONY: test integration smoke live fmt check budget

# plenary busted, one headless nvim per spec file.
test:
	nvim --headless -u tests/minimal_init.lua \
	  -c "PlenaryBustedDirectory tests/spec { minimal_init = 'tests/minimal_init.lua', sequential = true }"

# Real keys into real floats, one headless nvim per file. Writes nothing.
integration:
	nvim --headless -u tests/minimal_init.lua \
	  -c "PlenaryBustedDirectory tests/integration { minimal_init = 'tests/minimal_init.lua', sequential = true }"

smoke:
	@for t in tests/smoke/*.sh; do [ -e "$$t" ] || continue; echo "== $$t"; bash "$$t" || exit 1; done

# Budgets of the Lua base port (CONTRACT.md): each fails until its package lands.
budget:
	nvim --headless -u tests/minimal_init.lua \
	  -c "PlenaryBustedDirectory tests/budget { minimal_init = 'tests/minimal_init.lua', sequential = true }"

fmt:
	stylua .

check:
	stylua --check .

# Needs the owner's real config and tmux; measures contrast in three themes.
live:
	bash tests/live/legend_contrast.sh
