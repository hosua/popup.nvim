--- The handle every popup.ui window returns, and the registry of open windows (one per id). A kind
--- (`popup.ui.kinds.<kind>`, or confirm) supplies `create(h) -> ctl` and this module does the rest:
--- replace-by-id, the answer/close order, focus back to the origin window, `on_choice`/`on_close`.
---
--- `ctl` is what a kind returns: `{ win, close(), set_title(text, danger) }` plus whatever the kind keeps.
--- A kind ends its window with `h:answer(key)` (a choice or a submit: `on_choice`/`on_submit` runs, reason
--- "select") or `h:quit()` (cancel: reason "quit"); everything else goes through `h:close(reason)`.
local M = {}

--- Open handles by id: one window per id.
--- @type table<string, table>
M.open_lists = {}

--- The callback an answer goes to: `on_choice` for a confirm, `on_submit` for input and form (lists answer through their own keys).
local ANSWER = { confirm = "on_choice", input = "on_submit", form = "on_submit" }

local Handle = {}
Handle.__index = Handle
M.Handle = Handle

--- A callback that raised: reported, never rethrown (opentui.session `call`): the window goes on as if it returned.
local function report(h, what, err)
  vim.notify(("popup.ui: %s of %q failed: %s"):format(what, h.norm.id, tostring(err)), vim.log.levels.ERROR)
end

--- @param name string
--- @param ... any
local function call(h, name, ...)
  local fn = h.norm[name]
  if fn then
    local ok, err = pcall(fn, ...)
    if not ok then
      report(h, name, err)
    end
  end
end

--- @return boolean
function Handle:is_open()
  return not self.closed
end

--- Close the window. `reason` is what `on_close` hears ("quit" by default; "select" after an answer,
--- "replaced" when another window took the id). An unanswered confirm answers `on_choice(nil)` first.
--- @param reason string|nil
function Handle:close(reason)
  if self.closed then
    return
  end
  self.closed = true
  reason = reason or "quit"
  if M.open_lists[self.norm.id] == self then
    M.open_lists[self.norm.id] = nil
  end
  local function close_window()
    if self.ctl then
      local ok, err = pcall(self.ctl.close)
      if not ok then
        report(self, "close", err)
      end
    end
    local origin = self.origin
    if self.had_focus and origin and vim.api.nvim_win_is_valid(origin) and vim.api.nvim_get_current_win() ~= origin then
      pcall(vim.api.nvim_set_current_win, origin)
    end
  end
  -- A replaced window outlives the call that replaced it (the reference tore it down after its grace timer: `open` returned with
  -- both floats up): closed and announced one tick later, so `open` never changes the window list under its caller's feet.
  if reason ~= "replaced" then
    close_window()
  end
  -- What the reference did: the window is gone and focus is back before anyone is told, and the telling is a later tick
  -- (never re-entrant: `ui.confirm(a)` then `ui.confirm(b)` with one id returns before `a` hears "replaced").
  vim.schedule(function()
    if reason == "replaced" then
      close_window()
    end
    if not self.answered then
      self.answered = true
      call(self, ANSWER[self.norm.kind], nil)
    end
    call(self, "on_close", reason)
  end)
end

--- Move the cursor into the window.
function Handle:focus()
  if self.ctl and vim.api.nvim_win_is_valid(self.ctl.win) then
    pcall(vim.api.nvim_set_current_win, self.ctl.win)
  end
end

--- Give the cursor back to the window it came from.
function Handle:blur()
  if self.origin and vim.api.nvim_win_is_valid(self.origin) then
    pcall(vim.api.nvim_set_current_win, self.origin)
  end
end

--- Retitle: `h:set_title("Delete?", { danger = true })` draws the title in the danger colour until the next
--- call without `danger`.
--- @param text string|{ text: string|nil, danger: boolean|nil }
--- @param opts { danger: boolean|nil }|nil
function Handle:set_title(text, opts)
  if type(text) == "table" then
    opts = text
    text = opts.text
  end
  self.norm.title = text or self.norm.title
  if self.ctl then
    self.ctl.set_title(text, opts and opts.danger)
  end
end

--- `update { title = , danger = }` is all a confirm changes.
--- @param patch table
function Handle:update(patch)
  for k in pairs(patch) do
    if k ~= "title" and k ~= "danger" then
      error(("update: a confirm has no %q to change"):format(k), 2)
    end
  end
  self:set_title(patch.title, { danger = patch.danger })
end

local function wire(norm)
  local copy = vim.deepcopy(norm, true)
  for k, v in pairs(copy) do
    if type(v) == "function" then
      copy[k] = nil
    end
  end
  return copy
end

--- Answer the window: the callback runs while the window is still open, then it closes with reason "select".
--- @param ... any the answer (a choice key, the text, the form values)
function Handle:answer(...)
  if self.answered or self.closed then
    return
  end
  self.answered = true
  call(self, ANSWER[self.norm.kind], ...)
  self.had_focus = self.ctl ~= nil and vim.api.nvim_get_current_win() == self.ctl.win
  self:close "select"
end

--- Cancel the window (Esc, q, focus lost).
function Handle:quit()
  if self.closed then
    return
  end
  self.had_focus = self.ctl ~= nil and vim.api.nvim_get_current_win() == self.ctl.win
  self:close "quit"
end

--- Open (or refocus, or replace) the window for a normalised spec of any kind.
--- @param norm table normalised spec with `kind` and `id`
--- @param create fun(h: table): table builds the window; called with the new handle
--- @return table handle
function M.open(norm, create)
  local existing = M.open_lists[norm.id]
  if existing and not existing.closed then
    if vim.deep_equal(wire(existing.norm), wire(norm)) then
      if existing.norm.modal ~= false then
        existing:focus()
      end
      return existing
    end
    existing:close "replaced"
  end
  -- A window is always entered in normal mode (opentui's terminal window ended Insert and Visual; CONTRACT-behaviour 5): leave
  -- Insert, Replace, Visual and Select first, synchronously, so the reducers and maps below see a normal-mode editor.
  if vim.api.nvim_get_mode().mode:find "^[iRvVsS\22\19]" then
    vim.cmd "stopinsert"
    vim.api.nvim_feedkeys(vim.keycode "<Esc>", "nx", false)
  end
  local h = setmetatable({ norm = norm, origin = vim.api.nvim_get_current_win() }, Handle)
  M.open_lists[norm.id] = h
  local ok, ctl = pcall(create, h)
  if not ok then
    h.closed = true
    M.open_lists[norm.id] = nil
    vim.notify("popup.ui: cannot open the window: " .. tostring(ctl), vim.log.levels.ERROR)
    call(h, ANSWER[norm.kind], nil)
    return h
  end
  h.ctl = ctl
  return h
end

-- Every method may be called from any context. In a luv callback (a "fast event") the editor API is off limits (E5560), so the
-- call is marshalled onto the main loop; anywhere else it runs now. Nothing is ever called back from inside `open`.
for _, name in ipairs { "close", "focus", "blur", "set_title", "update", "answer", "quit" } do
  local method = Handle[name]
  Handle[name] = function(self, ...)
    if vim.in_fast_event() then
      local args = vim.F.pack_len(...)
      vim.schedule(function()
        method(self, vim.F.unpack_len(args))
      end)
      return
    end
    return method(self, ...)
  end
end

return M
