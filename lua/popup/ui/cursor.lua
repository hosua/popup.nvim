--- Hide the cursor while a popup.ui window has it: a window with a selection band has no cursor of its
--- own (opentui drew them in a terminal that hid it). `guicursor` is global, so it is changed while the
--- window is current and put back when the cursor leaves or the window closes.
local M = {}

local saved
local count = 0

function M.hide(win)
  vim.api.nvim_set_hl(0, "PopupUIHiddenCursor", { blend = 100, nocombine = true })
  if not saved then
    saved = vim.o.guicursor
  end
  count = count + 1
  vim.o.guicursor = "a:PopupUIHiddenCursor"
end

function M.restore(_)
  if count > 0 then
    count = count - 1
  end
  if count == 0 and saved then
    vim.o.guicursor = saved
    saved = nil
  end
end

return M
