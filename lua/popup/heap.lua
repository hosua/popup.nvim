--- Give Neovim's freed C heap back after a popup closes.
---
--- A popup is a buffer and a window. Closing it frees both, but glibc keeps the freed chunks that sit
--- below a live one, so the server's RSS stays at its high-water mark (300 popups of 200 lines left
--- +26M after `popup.clear()`, +4M after a `malloc_trim`). opentui.nvim already owns the fix
--- (`opentui.heap`: a debounced Lua collection and `malloc_trim`, switched off by `trim_heap = false`),
--- so this module only tells it when a popup window went away. It never requires opentui.nvim to be
--- there: without it, nothing happens.
local M = {}

local owned = {}
local watching = false

--- Ask opentui.heap for a debounced trim (a later call moves it back). No-op without opentui.nvim.
function M.release()
  for win in pairs(owned) do
    if not vim.api.nvim_win_is_valid(win) then
      owned[win] = nil
    end
  end
  local ok, heap = pcall(require, "opentui.heap")
  if ok and type(heap) == "table" and type(heap.release) == "function" then
    pcall(heap.release)
  end
end

--- Remember a window popup.nvim opened; when it closes, `release` runs.
--- One WinClosed autocommand serves every popup window (none is added per window).
--- @param win integer
function M.track(win)
  owned[win] = true
  if watching then
    return
  end
  watching = true
  vim.api.nvim_create_autocmd("WinClosed", {
    group = vim.api.nvim_create_augroup("PopupHeap", { clear = true }),
    callback = function(args)
      local w = tonumber(args.match)
      if w and owned[w] then
        owned[w] = nil
        M.release()
      end
    end,
  })
end

--- How many popup windows are tracked (for tests).
--- @return integer
function M.tracked()
  local n = 0
  for _ in pairs(owned) do
    n = n + 1
  end
  return n
end

return M
