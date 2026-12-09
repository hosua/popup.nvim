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

local handle = require "popup.ui.handle"

--- Open handles by id: one window per id.
M.open_lists = handle.open_lists

local function open_confirm(norm)
  return handle.open(norm, function(h)
    return confirm.open(norm, {
      on_choice = function(key)
        h:answer(key)
      end,
      on_quit = function()
        h:quit()
      end,
    })
  end)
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
  -- Like opentui's `confirm_sync`: wait in slices so timers, `vim.schedule` and an external `h:close()` run, and between slices
  -- hand the keys that were typed to the window. A blocking `getcharstr()` would not notice the dialog ending behind its back.
  while not done do
    if vim.wait(25, function()
      return done
    end, 5) then
      break
    end
    vim.cmd "redraw"
    while not done do
      local ok, ch = pcall(vim.fn.getcharstr, 0)
      if not ok or ch == nil or ch == "" then
        break
      end
      -- C-c does nothing in these windows (house rule)
      if ch ~= "\3" and h.ctl then
        h.ctl.key(confirm.key_name(ch))
      end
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

--- The other kinds are separate work packages. Each one is a module `popup.ui.kinds.<kind>` exporting
--- `open(spec) -> handle` (built with `popup.ui.handle.open`); until it exists, calling the kind says which package is missing.
for _, kind in ipairs { "list", "table", "tree", "preview", "tabs", "input", "form", "toast", "notice", "app" } do
  M[kind] = function(...)
    local ok, mod = pcall(require, "popup.ui.kinds." .. kind)
    if not ok then
      if not tostring(mod):find("module 'popup.ui.kinds." .. kind, 1, true) then
        error(mod, 2)
      end
      error(("popup.ui.%s is not implemented yet (see CONTRACT.md, work packages)"):format(kind), 2)
    end
    return mod.open(...)
  end
end

return M
