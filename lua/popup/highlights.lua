--- Highlight groups. Every group is a `default = true` link, so a theme or
--- the user wins. Importance colours follow the config rules: error red,
--- warn yellow, ok green, info blue (the Diagnostic groups).
---
--- Call `apply()` whenever a window opens, not only on ColorScheme: NvChad's
--- base46 swaps themes without firing that autocmd.
local M = {}

M.LINKS = {
  PopupNormal = "NormalFloat",
  PopupBorder = "FloatBorder",
  PopupTitle = "Title",
  PopupFooter = "Comment",
  PopupGroup = "Title",
  PopupLabel = "Normal",
  PopupHint = "Comment",
  PopupSelect = "PmenuSel",
  PopupMark = "DiagnosticOk",
  PopupBullet = "Special",
  PopupKey = "Special",
  PopupKeyDesc = "Comment",
  PopupError = "DiagnosticError",
  PopupWarn = "DiagnosticWarn",
  PopupOk = "DiagnosticOk",
  PopupInfo = "DiagnosticInfo",
}

--- Define groups from a name -> link-or-attrs table. A string is a link,
--- a table is a set of attributes (`{ bold = true }`). Always `default`.
--- @param groups table<string, string|table>
function M.define(groups)
  for name, target in pairs(groups) do
    if type(target) == "table" then
      vim.api.nvim_set_hl(0, name, vim.tbl_extend("force", target, { default = true }))
    else
      vim.api.nvim_set_hl(0, name, { link = target })
    end
  end
end

--- Groups whose text sits on a background that may not suit them, with the
--- backgrounds they are drawn on ("border" = the border row: title and
--- footer; "body" = the window interior).
M.GUARDED = {
  PopupTitle = { "border" },
  PopupFooter = { "border" },
  PopupKey = { "border", "body" },
  PopupKeyDesc = { "border", "body" },
  PopupHint = { "body" },
  PopupGroup = { "body" },
  PopupBullet = { "body" },
  PopupMark = { "body" },
  PopupError = { "body" },
  PopupWarn = { "body" },
  PopupOk = { "body" },
  PopupInfo = { "body" },
}

M.MIN_CONTRAST = 4.5

--- Suffix of the private group a failing guarded group is linked to.
M.GUARD_SUFFIX = "Guard"

--- Pure: which guarded groups need a derived colour.
--- `read(group, attr)` returns the resolved (links followed) 0xRRGGBB of
--- `attr` ("fg"|"bg") or nil. Returns name -> "#rrggbb" for failing groups
--- only; a group that already passes is absent.
--- @param read fun(group: string, attr: string): integer|nil
--- @param o { background: string|nil, min: number|nil, skip: (fun(group: string): boolean)|nil }|nil
--- @return table<string, string>
function M.compute(read, o)
  o = o or {}
  local color = require "popup.color"
  local min = o.min or M.MIN_CONTRAST
  local function hex(groups, attr)
    for _, g in ipairs(groups) do
      local v = read(g, attr)
      if v then
        return color.from_int(v)
      end
    end
  end
  local light = o.background == "light"
  local normal_bg = hex({ "Normal" }, "bg")
  local page_default = light and "#ffffff" or "#000000"
  -- A border without a background of its own shows the editor (Normal) under
  -- the title and legend, not the float interior (measured live), so judge
  -- against every candidate.
  local border = hex({ "PopupBorder", "FloatBorder" }, "bg")
  local body = hex({ "PopupNormal", "NormalFloat", "Normal" }, "bg") or normal_bg
  local bgs = {
    border = border and { border }
      or { normal_bg or page_default, hex({ "NormalFloat" }, "bg") or body or page_default },
    body = { body or page_default },
  }
  local text = hex({ "PopupNormal", "NormalFloat", "Normal" }, "fg") or (light and "#000000" or "#ffffff")
  local out = {}
  for name, where in pairs(M.GUARDED) do
    if not (o.skip and o.skip(name)) then
      local base = M.LINKS[name]
      local c = hex({ base }, "fg")
      if c then
        local list = {}
        for _, w in ipairs(where) do
          vim.list_extend(list, bgs[w])
        end
        local cur, changed = c, false
        -- A pass can undo the one before it: repeat until nothing moves.
        for _ = 1, 3 do
          for _, bg in ipairs(list) do
            local ch
            cur, ch = color.guard(cur, bg, text, min)
            changed = changed or ch
          end
        end
        if changed then
          out[name] = cur
        end
      end
    end
  end
  return out
end

local function read_hl(group, attr)
  local ok, h = pcall(vim.api.nvim_get_hl, 0, { name = group, link = false })
  if not ok or type(h) ~= "table" then
    return nil
  end
  return h[attr]
end

--- A group the user (or theme) set on purpose: not a link, has a colour, or
--- links somewhere other than our default or our own guard group.
local function explicit(name)
  local ok, h = pcall(vim.api.nvim_get_hl, 0, { name = name, link = true })
  if not ok or type(h) ~= "table" then
    return false
  end
  if h.link then
    return h.link ~= M.LINKS[name] and h.link ~= name .. M.GUARD_SUFFIX
  end
  return h.fg ~= nil
end

local function guard()
  local derived = M.compute(read_hl, { background = vim.o.background, skip = explicit })
  for name, base in pairs(M.LINKS) do
    if M.GUARDED[name] then
      local target = name .. M.GUARD_SUFFIX
      if derived[name] then
        local attrs = vim.api.nvim_get_hl(0, { name = base, link = false })
        attrs = vim.tbl_extend("force", attrs, { fg = tonumber(derived[name]:sub(2), 16) })
        attrs.default, attrs.link = nil, nil
        vim.api.nvim_set_hl(0, target, attrs)
        if not explicit(name) then
          vim.api.nvim_set_hl(0, name, { link = target })
        end
      elseif not explicit(name) then
        vim.api.nvim_set_hl(0, name, { link = base })
      end
    end
  end
end

local watching = false
local function watch()
  if watching then
    return
  end
  watching = true
  local g = vim.api.nvim_create_augroup("PopupHighlights", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = g,
    callback = function()
      M.apply(true)
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = g,
    pattern = { "NvThemeReload", "Base46Reload" },
    callback = function()
      M.apply(true)
    end,
  })
end

-- Groups whose colours decide the result of apply(): everything the Popup*
-- groups link to or are guarded against, plus the Popup* groups themselves
-- (a user or theme override).
local SIGNATURE_GROUPS
local function signature_groups()
  if not SIGNATURE_GROUPS then
    local seen, list = {}, {}
    local function add(n)
      if not seen[n] then
        seen[n] = true
        list[#list + 1] = n
      end
    end
    for _, n in ipairs { "Normal", "NormalFloat", "FloatBorder" } do
      add(n)
    end
    for name, base in pairs(M.LINKS) do
      add(name)
      add(base)
    end
    table.sort(list)
    SIGNATURE_GROUPS = list
  end
  return SIGNATURE_GROUPS
end

--- Cheap fingerprint of the inputs of apply(): 'background' and the resolved
--- fg/bg of every input group. Compared as numbers, no string building.
local function inputs_changed()
  local last = M._last
  local groups = signature_groups()
  local fresh = last == nil
  local cur = last or {}
  local i = 1
  local bg = vim.o.background == "light" and 1 or 0
  if cur[i] ~= bg then
    cur[i], fresh = bg, true
  end
  for _, n in ipairs(groups) do
    local h = vim.api.nvim_get_hl(0, { name = n, link = false })
    local fg, b = h.fg or -1, h.bg or -1
    if cur[i + 1] ~= fg or cur[i + 2] ~= b then
      cur[i + 1], cur[i + 2], fresh = fg, b, true
    end
    i = i + 2
  end
  M._last = cur
  return fresh
end

--- Define the Popup* groups and guard the text ones. Idempotent: it does
--- nothing when the colours it depends on have not changed since the last
--- call (a theme swap that fires no ColorScheme still changes them).
--- @param force boolean|nil redo the work even when nothing changed
function M.apply(force)
  watch()
  if not inputs_changed() and not force then
    return
  end
  -- nvim_set_hl(default = true) can overwrite a group set through the API,
  -- so a guarded group the user set is left out of the defaults.
  local links = {}
  for name, target in pairs(M.LINKS) do
    if not (M.GUARDED[name] and explicit(name)) then
      links[name] = target
    end
  end
  M.define(links)
  guard()
  -- Our own writes changed the inputs: fingerprint the settled state.
  M._last = nil
  inputs_changed()
end

--- 'winhighlight' string from { from, to } pairs, in order.
--- @param pairs_ string[][]
--- @return string
function M.winhl(pairs_)
  local out = {}
  for _, p in ipairs(pairs_) do
    out[#out + 1] = p[1] .. ":" .. p[2]
  end
  return table.concat(out, ",")
end

--- The map every Popup float uses unless the caller gives its own.
M.WINHL = M.winhl {
  { "NormalFloat", "PopupNormal" },
  { "FloatBorder", "PopupBorder" },
  { "FloatTitle", "PopupTitle" },
  { "FloatFooter", "PopupFooter" },
}

return M
