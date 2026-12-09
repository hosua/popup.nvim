#!/usr/bin/env bash
# Cell-for-cell check of popup.ui against the frames captured from the OpenTUI reference (tests/parity/goldens).
#
#   NVIM_CONFIG_REPO=<lua-base config checkout>  bash tests/parity/run.sh [scenario.par ...]
#
# Needs the parity harness of the config (scripts/parity/parity.py) and tmux. The goldens were captured once with
#   parity.py capture --target opentui --repo <opentui-rewrite checkout> tests/parity/scenarios/*.par --out tests/parity/goldens
# `tests/parity/overlay` holds the config files the swap changes (danger.lua calls popup.ui instead of opentui.ui).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
cfg=${NVIM_CONFIG_REPO:?set NVIM_CONFIG_REPO to the lua-base config checkout}
scenarios=("$@")
[ ${#scenarios[@]} -gt 0 ] || scenarios=("$here"/scenarios/*.par)
exec python3 "$cfg/scripts/parity/parity.py" check --target lua --repo "$cfg" --repeat "${PARITY_REPEAT:-1}" \
  --override "popup.nvim=$root" --overlay "$here/overlay" \
  "${scenarios[@]}" --golden "$here/goldens"
