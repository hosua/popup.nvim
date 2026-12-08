--- Shared definition of "destructive" plus the y/n gate in front of it.
---
--- The bar for listing something here is narrow on purpose. reset_buffer and
--- reset_hunk throw away work git has no copy of; reset_buffer_index only
--- loses staging, which git add restores, but it is still a surprise worth
--- confirming. Everything else gitsigns exposes is read-only or trivially
--- reversible and stays unmarked -- if everything is red, nothing is.

local M = {}

--- Highlight group used to mark destructive entries. DiagnosticError is red in
--- every base46 theme and follows a colourscheme change for free.
M.hl = "DiagnosticError"

--- @type table<string, string> gitsigns command -> why it is destructive
M.gitsigns = {
  reset_buffer = "Discards every unstaged change in this buffer. Git has no copy of them; this cannot be undone.",
  reset_buffer_index = "Unstages the whole buffer. File contents survive -- only the staging is lost, and git add puts it back.",
  reset_hunk = "Discards the hunk under the cursor. Git has no copy of it; this cannot be undone.",
}

--- @param cmd string
--- @return string|nil reason
function M.gitsigns_reason(cmd)
  return M.gitsigns[cmd]
end

--- Word-wrap `text` into lines of at most `width` cells; an empty line stays one.
--- @param text string
--- @param width integer
--- @return string[]
local function wrap(text, width)
  local lines, line = {}, ""
  for word in text:gmatch "%S+" do
    if line ~= "" and vim.fn.strdisplaywidth(line .. " " .. word) > width then
      lines[#lines + 1] = line
      line = word
    else
      line = line == "" and word or (line .. " " .. word)
    end
  end
  if line ~= "" then
    lines[#lines + 1] = line
  end
  return lines
end

--- The ui.confirm spec for `action`. Pure, so the spec test can validate it.
--- @param action string
--- @param reason string|nil
--- @return table
function M.confirm_spec(action, reason)
  local lines = reason and wrap(reason, 64) or {}
  return {
    id = "danger.confirm",
    title = "Run " .. action .. "?",
    danger = true,
    lines = lines,
    choices = {
      { key = "y", label = "yes, run it", danger = true },
      { key = "n", label = "no, cancel", default = true },
    },
  }
end

--- Ask in a danger-coloured dialog and hand the answer to `on_answer(approved)` once the dialog
--- is gone and focus is back where it was, so a command run from there acts on the buffer the
--- user was in, not on the dialog. Defaults to "no": <Esc>, q and a stray <CR> cancel.
---
--- Not `ui.confirm.sync`: that blocks inside the caller, and a blocked caller can neither redraw
--- the dialog nor give it the terminal keyboard (opentui.nvim limitation, see DECISIONS.md).
--- @param action string What is about to run, e.g. ":Gitsigns reset_buffer"
--- @param reason string|nil Why it is dangerous
--- @param on_answer fun(approved: boolean)
function M.ask(action, reason, on_answer)
  local answer
  local spec = M.confirm_spec(action, reason)
  spec.on_choice = function(key)
    answer = key
  end
  spec.on_close = function()
    vim.schedule(function()
      on_answer(answer == "y")
    end)
  end
  require("popup.ui").confirm(spec)
end

--- Run `fn` only if the user approves (see `ask`); otherwise say it was cancelled.
--- @param action string
--- @param reason string|nil
--- @param fn function
function M.guard(action, reason, fn)
  M.ask(action, reason, function(approved)
    if not approved then
      vim.notify("Cancelled: " .. action, vim.log.levels.INFO, { title = "Aborted" })
      return
    end
    fn()
  end)
end

return M
