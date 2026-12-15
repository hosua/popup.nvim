#!/usr/bin/env bash
# Live check in the real config: a list menu and a confirm, opened in catppuccin, ashes and
# one_light. Title, body and legend must reach 4.5:1, and the legend must show icons, not
# <CR>/<Space>/<Esc>. Theme switches the way <leader>th does (no event). Colours need
# `tmux capture-pane -e`; the base46 cache is copied so the real one is never touched.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
lib=${LIVE_LIB:-$HOME/.config/nvim/scripts/live_lib.sh}
[ -f "$lib" ] || lib=$(ls "$HOME"/.claude/worktrees/nvim/*/scripts/live_lib.sh 2>/dev/null | head -1)
[ -f "${lib:-}" ] || { echo "live legend_contrast: live_lib.sh not found, skipping"; exit 0; }
# shellcheck disable=SC2034
LIVE_ISOLATE="base46"
# shellcheck source=/dev/null
source "$lib"
live_setup
cp -r "$LIVE_REAL_DATA/base46" "$LIVE_TMP/data/nvim/base46"
live_nvim 150 40
srv="$LIVE_TMP/server"
smoke_keys ":call writefile([v:servername], '$srv')" Enter
rx() { nvim --server "$(cat "$srv")" --remote-expr "$1"; }
colors() { tmux -L "$SMOKE_SOCK" capture-pane -p -e; }
# Load THIS checkout, not the one the config points at.
smoke_keys ":lua vim.opt.rtp:prepend('$root'); for k in pairs(package.loaded) do if k:match('^popup') then package.loaded[k] = nil end end" Enter
smoke_keys ":lua assert(vim.api.nvim_get_runtime_file('lua/popup/keys.lua', false)[1] == '$root/lua/popup/keys.lua')" Enter
smoke_reject 'E[0-9]+:'
fail() { echo "  FAIL $*"; live_teardown; exit 1; }
for theme in catppuccin ashes one_light; do
  rx "luaeval('(function() require(\"nvconfig\").base46.theme=\"$theme\"; require(\"base46\").load_all_highlights() return 1 end)()')" >/dev/null
  sleep 1.5
  nbg=$(rx "luaeval('string.format(\"%d,%d,%d\", bit.rshift(vim.api.nvim_get_hl(0,{name=\"Normal\",link=false}).bg,16), bit.band(bit.rshift(vim.api.nvim_get_hl(0,{name=\"Normal\",link=false}).bg,8),255), bit.band(vim.api.nvim_get_hl(0,{name=\"Normal\",link=false}).bg,255))')")
  for what in menu confirm single notice; do
    if [ "$what" = menu ]; then smoke_keys ":Popup demo" Enter
    elif [ "$what" = single ]; then
      smoke_keys ":lua require('popup.confirm').open({title='Notice', menu=true, choices={{key='o',label='OK',value=1}}, on_choice=function() end})" Enter
    elif [ "$what" = notice ]; then
      smoke_keys ":lua require('opentui.ui').notice({'Connection failed', 'host unreachable'}, {level='error', title='SQL', wait=true})" Enter
    else
      smoke_keys ":lua require('popup.confirm').open({title='Load session', menu=true, remember_keys={'<S-CR>'}, choices={{key='y',label='Load it',value=1},{key='n',label='Start empty',value=2}}, on_choice=function() end})" Enter; fi
    sleep 1
    cap=$(colors)
    plain=$(tmux -L "$SMOKE_SOCK" capture-pane -p)
    echo "$plain" | grep -qE '<CR>|<Space>|<Esc>|<S-CR>' && fail "$theme/$what: angle-bracket key names in the legend"
    [ "$what" = menu ] && { echo "$plain" | grep -q 'q/Esc' || fail "$theme/menu: legend lacks q/Esc"; }
    [ "$what" = confirm ] && { echo "$plain" | grep -q '⇧⏎' || fail "$theme/confirm: legend lacks ⇧⏎"; }
    [ "$what" != menu ] && { echo "$plain" | grep -q 'C-c' && fail "$theme/$what: legend lists C-c"; }
    out=$(echo "$cap" | python3 -I "$root/tests/live/cells.py" "$nbg") || { echo "$out"; echo "$plain"; fail "contrast on $theme/$what"; }
    echo "== $theme/$what: $(echo "$out" | sed 's/ at .*//' | tr '\n' ';')"
    smoke_keys q
    sleep 0.5
    smoke_keys Escape
  done
done
smoke_reject 'E[0-9]+:'
live_teardown
echo "live legend_contrast: ok"
