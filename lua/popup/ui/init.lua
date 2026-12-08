--- `require("popup.ui")`: windows declared from Lua. Pass a plain table, get a handle. The same names and the
--- same spec schema as `require("opentui.ui")` had, so a plugin's change is the `require`.
---
---   ui.confirm { title = "Discard", danger = true, lines = { "…" }, choices = { { key = "y", label = "discard" }, { key = "n", label = "keep", default = true } }, on_choice = function(key) end }
---   local key = ui.confirm.sync(spec)        -- blocks, returns the key (nil when cancelled)
---   ui.confirm.yn("Delete 3 files?", function(choice) end, opts)   -- "y", "n" or nil
---
--- Only `confirm` exists in this package; the other kinds raise "not implemented yet" naming their package
--- (see CONTRACT.md, work packages).
local confirm = require "popup.ui.confirm"

local M = {}

--- What this copy can do, as booleans, so a plugin feature-detects instead of probing.
M.features = { confirm = true, esc = true, close_restores_focus = true }

--- Open handles by id: one window per id.
--- @type table<string, table>
M.open_lists = {}

local Handle = {}
Handle.__index = Handle

local function report(h, what, err)
  vim.schedule(function()
    vim.notify(("popup.ui: %s of %q failed: %s"):format(what, h.norm.id, tostring(err)), vim.log.levels.ERROR)
  end)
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
  if self.ctl then
    self.ctl.close()
  end
  local origin = self.origin
  if self.had_focus and origin and vim.api.nvim_win_is_valid(origin) and vim.api.nvim_get_current_win() ~= origin then
    pcall(vim.api.nvim_set_current_win, origin)
  end
  if not self.answered then
    self.answered = true
    call(self, "on_choice", nil)
  end
  call(self, "on_close", reason)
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

local function open_confirm(norm)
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
  local h = setmetatable({ norm = norm, origin = vim.api.nvim_get_current_win() }, Handle)
  M.open_lists[norm.id] = h
  local ok, ctl = pcall(confirm.open, norm, {
    on_choice = function(key)
      if h.answered then
        return
      end
      h.answered = true
      call(h, "on_choice", key)
      h.had_focus = vim.api.nvim_get_current_win() == h.ctl.win
      h:close "select"
    end,
    on_quit = function()
      if h.closed then
        return
      end
      h.had_focus = h.ctl and vim.api.nvim_get_current_win() == h.ctl.win
      h:close "quit"
    end,
  })
  if not ok then
    h.closed = true
    M.open_lists[norm.id] = nil
    vim.notify("popup.ui: cannot open the window: " .. tostring(ctl), vim.log.levels.ERROR)
    call(h, "on_choice", nil)
    return h
  end
  h.ctl = ctl
  return h
end

--- A question with a few choices. `spec.on_choice(key)` gets the key of the choice, or nil when cancelled.
--- @param spec table
--- @return table handle
local function open(spec)
  if type(spec) == "table" and spec.parent ~= nil then
    -- `parent` said "draw inside that window's process"; every window is a float here, stacked by zindex
    spec = vim.tbl_extend("force", {}, spec)
    spec.parent = nil
  end
  return open_confirm(confirm.normalize(spec))
end

--- Whether anyone can see and answer a window: a UI is attached.
--- @type fun(): boolean
M.has_ui = function()
  return #vim.api.nvim_list_uis() > 0
end

--- Block until the confirm is answered; returns the key, nil when cancelled. With no UI attached nobody can
--- answer: it opens nothing and answers the key of the `default` choice (nil when none), also passed to `on_choice`.
--- @param spec table
--- @return string|nil
local function sync(spec)
  if type(spec) ~= "table" then
    error("spec: expected a table, got " .. type(spec), 2)
  end
  local done, result = false, nil
  local copy = vim.tbl_extend("force", spec, {
    on_choice = function(key)
      done, result = true, key
      if spec.on_choice then
        spec.on_choice(key)
      end
    end,
  })
  if not M.has_ui() then
    local norm = confirm.normalize(copy)
    local key
    for _, c in ipairs(norm.choices) do
      if c.default then
        key = c.key
      end
    end
    copy.on_choice(key)
    return key
  end
  local mode = vim.fn.mode()
  local h = open(copy)
  if not done and not h:is_open() then
    return nil
  end
  while not done do
    vim.cmd "redraw"
    local ok, ch = pcall(vim.fn.getcharstr)
    if not ok then
      h:close "quit"
    elseif ch ~= "\3" and h.ctl then
      h.ctl.key(confirm.key_name(ch))
    end
  end
  if not mode:find "^[itR]" then
    vim.cmd "stopinsert"
  end
  return result
end

local function quick(message, on_choice, opts, with_cancel)
  opts = opts or {}
  if type(opts) ~= "table" then
    error("opts: expected a table, got " .. type(opts), 3)
  end
  for _, k in ipairs { "choices", "lines", "on_choice" } do
    if opts[k] ~= nil then
      error(("opts.%s: not an option of confirm.%s (it sets its own)"):format(k, with_cancel and "ync" or "yn"), 3)
    end
  end
  if type(message) == "string" then
    message = vim.split(message, "\n", { plain = true })
  end
  if type(message) ~= "table" then
    error("message: expected a string or a list of strings, got " .. type(message), 3)
  end
  local choices = { { key = "y", label = "yes" }, { key = "n", label = "no", default = true } }
  if with_cancel then
    choices[#choices + 1] = { key = "c", label = "cancel" }
  end
  return open(vim.tbl_extend("force", { title = "Confirm", fold_case = true }, opts, {
    lines = message,
    choices = choices,
    on_choice = on_choice,
  }))
end

M.confirm = setmetatable({
  sync = sync,
  yn = function(message, on_choice, opts)
    return quick(message, on_choice, opts, false)
  end,
  ync = function(message, on_choice, opts)
    return quick(message, on_choice, opts, true)
  end,
}, {
  __call = function(_, spec)
    return open(spec)
  end,
})

--- The other kinds are separate work packages: calling one says which.
for _, kind in ipairs { "list", "table", "tree", "preview", "tabs", "input", "form", "toast", "notice", "app" } do
  M[kind] = function()
    error(("popup.ui.%s is not implemented yet (see CONTRACT.md, work packages)"):format(kind), 2)
  end
end

return M
