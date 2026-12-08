--- What a popup.ui window does with the keyboard that is not the kind's own business. P1a grows this (dead-key maps, text mode, mouse);
--- the skeleton has the part confirm needs: a paste into a window that is not a text field is dropped, as the reference's TUI dropped it.
local M = {}

local orig
local count = 0

--- `vim.paste` is replaced while any popup.ui window exists: a paste whose current window is a popup.ui window is swallowed.
function M.guard_paste()
  count = count + 1
  if count > 1 then
    return
  end
  orig = vim.paste
  vim.paste = function(lines, phase)
    if vim.bo[vim.api.nvim_get_current_buf()].filetype == "popup-ui" then
      return true
    end
    return orig(lines, phase)
  end
end

--- Put `vim.paste` back with the last window.
function M.release_paste()
  if count == 0 then
    return
  end
  count = count - 1
  if count == 0 and orig then
    vim.paste = orig
    orig = nil
  end
end

return M
