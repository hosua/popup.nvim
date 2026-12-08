--- `ui.confirm`: a few lines and a few choices; the choice with its key (or the selected one on ⏎)
--- answers. Esc and q cancel. Twin of ts/src/lib/ui/confirm/{model,view}.ts and the confirm half of
--- opentui.dialog. Everything above `M.open` is pure (no windows) so specs can test it.
local keys = require "popup.ui.keys"
local levels = require "popup.ui.levels"
local rows = require "popup.ui.rows"
local u = require "popup.ui.util"

local M = {}
local dw = vim.fn.strdisplaywidth
local fail = u.fail

--- Fields every dialog kind takes.
M.COMMON = {
  id = true,
  title = true,
  width = true,
  height = true,
  renderer = true, -- accepted and ignored: there is one renderer
  modal = true,
  on_close = true,
  keys = true,
  on_action = true,
}
M.FIELDS = { danger = true, level = true, lines = true, choices = true, on_choice = true, fold_case = true }

--- Keys a confirm owns for itself; a choice cannot take them. `q` is free: a choice bound to it wins over cancel.
local RESERVED = { "j", "k", "<CR>", "<Esc>", "<Down>", "<Up>" }

local function reserved(key)
  local name = keys.to_tui(key)
  for _, r in ipairs(RESERVED) do
    if r == key or (name and keys.to_tui(r) == name) then
      return true
    end
  end
  return false
end

local counter = 0

--- Validate a confirm spec and return the normalised copy. Raises with the field path.
--- @param spec table
--- @return table norm
function M.normalize(spec)
  if type(spec) ~= "table" then
    fail("spec", "expected a table, got " .. u.typename(spec))
  end
  local allowed = vim.tbl_extend("force", {}, M.COMMON, M.FIELDS)
  u.reject_unknown(spec, allowed, "spec")
  local id = spec.id
  if id == nil then
    counter = counter + 1
    id = ("popup.ui.confirm#%d"):format(counter)
  end
  local norm = {
    kind = "confirm",
    id = u.expect_string(id, "id"),
    title = u.optional_string(spec.title, "title"),
    width = spec.width,
    height = spec.height,
    modal = spec.modal,
    on_close = u.callback(spec.on_close, "on_close"),
    on_action = u.callback(spec.on_action, "on_action"),
    keys = spec.keys,
  }
  norm.level = levels.check(spec.level, "level")
  norm.fold_case = u.optional_bool(spec.fold_case, "fold_case") or false
  norm.danger = u.optional_bool(spec.danger, "danger") or false
  if norm.danger then
    if norm.level ~= nil and norm.level ~= "danger" then
      fail("danger", ('danger = true is level = "danger", and level is %q'):format(norm.level))
    end
    norm.level = "danger"
  elseif norm.level == "danger" then
    norm.danger = true
  end
  norm.lines = {}
  if spec.lines ~= nil then
    u.expect_list(spec.lines, "lines")
    for i, l in ipairs(spec.lines) do
      norm.lines[i] = u.expect_string(l, ("lines[%d]"):format(i), { empty = true })
    end
  end
  if spec.choices == nil then
    fail("choices", "expected a non-empty list, got nil")
  end
  u.expect_list(spec.choices, "choices")
  if #spec.choices == 0 then
    fail("choices", "expected a non-empty list, got an empty one")
  end
  norm.choices = {}
  local seen, default_at = {}, nil
  for i, c in ipairs(spec.choices) do
    local path = ("choices[%d]"):format(i)
    if type(c) ~= "table" then
      fail(path, "expected a table, got " .. u.typename(c))
    end
    u.reject_unknown(c, { key = true, label = true, default = true, danger = true }, path)
    u.expect_string(c.key, path .. ".key")
    local name = keys.to_tui(c.key)
    if not name then
      fail(path .. ".key", ("unsupported key %q (use Neovim notation: y, <Space>, <C-x>)"):format(c.key))
    end
    if reserved(c.key) then
      fail(path .. ".key", ("%q moves or cancels the dialog and cannot answer it"):format(c.key))
    end
    if seen[name] then
      fail(path .. ".key", ("duplicate key %q (first used at %s)"):format(c.key, seen[name]))
    end
    seen[name] = path
    local default = u.optional_bool(c.default, path .. ".default")
    if default then
      if default_at then
        fail(path .. ".default", ("only one choice may be the default (choices[%d] already is)"):format(default_at))
      end
      default_at = i
    end
    norm.choices[i] = {
      key = c.key,
      label = u.expect_string(c.label, path .. ".label"),
      default = default,
      danger = u.optional_bool(c.danger, path .. ".danger"),
    }
  end
  norm.on_choice = u.callback(spec.on_choice, "on_choice")
  return norm
end

--- Whether a choice is drawn as danger: its own flag; in a danger dialog with no flags, every choice that
--- is not the default.
--- @param norm table
--- @param c table
--- @return boolean
function M.is_danger(norm, c)
  if c.danger ~= nil then
    return c.danger
  end
  if not norm.danger then
    return false
  end
  for _, x in ipairs(norm.choices) do
    if x.danger ~= nil then
      return false
    end
  end
  return not c.default
end

--- Window size in cells (inner width, height): `opentui.dialog.estimate` for a confirm.
--- @param norm table
--- @return integer width, integer height
function M.estimate(norm)
  local w = dw(levels.titled(norm.title, norm.level) or "") + 6
  w = math.max(w, 34)
  for _, l in ipairs(norm.lines) do
    w = math.max(w, dw(l) + 4)
  end
  for _, c in ipairs(norm.choices) do
    w = math.max(w, dw(c.label) + 10)
  end
  local h = 1 + #norm.lines + (#norm.lines > 0 and 1 or 0) + #norm.choices
  return w + 2, h
end

-- ---------------------------------------------------------------------------------- model
local function room_of(norm, page)
  return page == nil and math.huge or math.max(1, page - #norm.choices)
end

local function overflows(norm, page)
  return #norm.lines > room_of(norm, page)
end

local function max_scroll(norm, page)
  return overflows(norm, page) and (#norm.lines - room_of(norm, page)) or 0
end

--- @param norm table
--- @param page integer|nil rows of the window
--- @return table state
function M.init_state(norm, page)
  local d = 0
  for i, c in ipairs(norm.choices) do
    if c.default then
      d = i - 1
    end
  end
  return { norm = norm, cursor = d, page = page, scroll = 0 }
end

local function key_of(c)
  return keys.to_tui(c.key) or c.key
end

--- The legend entries: one per choice, then the moves, ⏎ and the cancel key last.
--- @param norm table
--- @param page integer|nil
--- @return table[] entries `{ key, desc }`
function M.legend(norm, page)
  local out = {}
  for _, c in ipairs(norm.choices) do
    local k = key_of(c)
    out[#out + 1] = { key = k == "return" and "enter" or k, desc = c.label, priority = 1 }
  end
  if overflows(norm, page) then
    out[#out + 1] = { key = "j/k", desc = "scroll", priority = 3 }
  elseif #norm.choices > 1 then
    out[#out + 1] = { key = "j/k", desc = "move", priority = 3 }
  end
  out[#out + 1] = { key = "enter", desc = "select", priority = 2 }
  local q_taken = false
  for _, c in ipairs(norm.choices) do
    q_taken = q_taken or key_of(c) == "q"
  end
  out[#out + 1] = { key = q_taken and "esc" or "esc/q", desc = "cancel", priority = 0 }
  return out
end

--- Keys in the order they leave a legend that does not fit, first to go first (`legendDropOrder` in ts/src/lib/legend.ts):
--- highest priority number first, later entries before earlier ones; priority 0 (cancel) never leaves.
--- @param entries table[] `{ key, desc, priority }`
--- @return string[]
function M.drop_order(entries)
  local list = {}
  for i, e in ipairs(entries) do
    if (e.priority or 1) > 0 then
      list[#list + 1] = { key = e.key, p = e.priority or 1, i = i }
    end
  end
  table.sort(list, function(a, b)
    if a.p ~= b.p then
      return a.p > b.p
    end
    return a.i > b.i
  end)
  return vim.tbl_map(function(x)
    return x.key
  end, list)
end

--- With `fold_case`: the choice a capital letter stands for, when no choice is the capital itself.
local function folded(norm, key)
  if not norm.fold_case or vim.fn.strchars(key) ~= 1 or key == key:lower() then
    return nil
  end
  for _, c in ipairs(norm.choices) do
    if key_of(c) == key:lower() then
      return c
    end
  end
end

--- One input to the state machine. `key` is a TUI key name (`y`, `return`, `escape`, `down`, `space`).
--- @param st table
--- @param a { type: "key", key: string }|{ type: "click", index: integer, select: boolean|nil }|{ type: "page", rows: integer }
--- @return table state
--- @return { type: "choice", choice: table }|{ type: "quit" }|nil effect
function M.reduce(st, a)
  local norm, n = st.norm, #st.norm.choices
  local function with(t)
    return vim.tbl_extend("force", st, t)
  end
  local function move(d)
    return with { cursor = math.max(0, math.min(n - 1, st.cursor + d)) }
  end
  local function scrolled(d)
    return with { scroll = math.max(0, math.min(max_scroll(norm, st.page), st.scroll + d)) }
  end
  if a.type == "page" then
    return with { page = a.rows, scroll = math.min(st.scroll, max_scroll(norm, a.rows)) }
  elseif a.type == "click" then
    local s = with { cursor = math.max(0, math.min(n - 1, a.index)) }
    local c = norm.choices[s.cursor + 1]
    if a.select and c then
      return s, { type = "choice", choice = c }
    end
    return s
  end
  local own
  for _, c in ipairs(norm.choices) do
    if key_of(c) == a.key then
      own = c
    end
  end
  own = own or folded(norm, a.key)
  if own then
    return st, { type = "choice", choice = own }
  end
  if a.key == "return" then
    local c = norm.choices[st.cursor + 1]
    return st, c and { type = "choice", choice = c } or nil
  elseif a.key == "escape" or a.key == "q" then
    return st, { type = "quit" }
  elseif a.key == "j" or a.key == "down" then
    return overflows(norm, st.page) and scrolled(1) or move(1)
  elseif a.key == "k" or a.key == "up" then
    return overflows(norm, st.page) and scrolled(-1) or move(-1)
  end
  return st
end

--- The smallest window a dialog is drawn in (`DIALOG_MIN_SIZE` in ts/src/lib/ui/Window.tsx); below it the window says so.
M.MIN_SIZE = { w = 20, h = 3 }

-- ---------------------------------------------------------------------------------- view
--- `<Space>` reads `space`; a plain character keeps its case.
--- @param key string
--- @return string
function M.shown_key(key)
  local inner = key:match "^<(.+)>$"
  return inner and inner:lower() or key
end

--- The rows of the window: lines, then one row per choice with the selected one as a band.
--- @param st table
--- @param size { w: integer, h: integer }
--- @param theme table { tokens, transparent, min_contrast }
--- @return { rows: table[], choice_rows: integer[] } rows has exactly `size.h` rows of `size.w` cells; choice_rows are 0-based
function M.render(st, size, theme)
  if size.w < M.MIN_SIZE.w or size.h < M.MIN_SIZE.h then
    return { rows = rows.too_small(size, M.MIN_SIZE), choice_rows = {} }
  end
  local norm = st.norm
  local lines = norm.lines
  local n_choices = #norm.choices
  local spare = size.h - n_choices - #lines
  local room = math.max(1, size.h - n_choices)
  local scroll = math.max(0, math.min(st.scroll, #lines - room))
  local shown = lines
  if spare < 0 or overflows(norm, size.h) then
    shown = vim.list_slice(lines, scroll + 1, scroll + room)
  end
  local blank_after = (spare >= 1 and #shown > 0) and 1 or 0
  local blank_before = spare >= 2 and 1 or 0
  local out = {}
  for _ = 1, blank_before do
    out[#out + 1] = {}
  end
  for _, l in ipairs(shown) do
    out[#out + 1] = { { t = "  " }, { t = rows.clip(l, math.max(1, size.w - 4)), fg = "fg" } }
  end
  for _ = 1, blank_after do
    out[#out + 1] = {}
  end
  local choice_rows = {}
  local key_w = 1
  for _, c in ipairs(norm.choices) do
    key_w = math.max(key_w, dw(M.shown_key(c.key)))
  end
  for i, c in ipairs(norm.choices) do
    local danger = M.is_danger(norm, c)
    local shown_key = M.shown_key(c.key)
    local segs = {
      { t = "  " },
      {
        t = shown_key .. (" "):rep(key_w - dw(shown_key)),
        fg = danger and "danger" or "key",
        bold = true,
        meaning = danger,
      },
      { t = "  " },
      {
        t = rows.clip(c.label, math.max(1, size.w - key_w - 6)),
        fg = danger and "danger" or "label",
        meaning = danger,
      },
    }
    choice_rows[i] = #out
    out[#out + 1] = rows.band(segs, i - 1 == st.cursor, size.w, theme)
  end
  return { rows = rows.pad(out, size.w, size.h, theme), choice_rows = choice_rows }
end

-- ---------------------------------------------------------------------------------- window
local NS = vim.api.nvim_create_namespace "popup_ui_confirm"

--- A key as Neovim reports it (`getcharstr`, `keytrans`) to the TUI's key name.
--- @param ch string
--- @return string
function M.key_name(ch)
  local t = vim.fn.keytrans(ch)
  if t == " " then
    t = "<Space>"
  end
  return keys.to_tui(t) or t
end

--- Open the window for a normalised confirm. `h` is the handle (`h.norm`); `answer(key|nil, reason)` is
--- called once, by the caller's glue, with the choice key or nil. Returns the controller.
--- @param norm table
--- @param hooks { on_choice: fun(key: string), on_quit: fun(), on_key: fun(lhs: string, action: string)|nil }
--- @return table ctl `{ win, buf, close, set_title, key(name), redraw }`
local function attach(norm, hooks, w, flags)
  local theme = require "popup.ui.theme"
  local settings = require "popup.ui.settings"
  local height = select(2, w.size())
  local f = w.float
  local st = M.init_state(norm, height)
  local function tokens()
    local r = theme.last or theme.resolve()
    return { tokens = r.tokens, transparent = r.transparent, min_contrast = settings.min_contrast() }
  end
  local ctl = { win = f.win, buf = f.buf, float = f, window = w, state = st }
  local function redraw()
    if not vim.api.nvim_buf_is_valid(f.buf) then
      return
    end
    -- the legend decides the window's width (it is widened to fit), so it goes first
    local _, rows_now = w.size()
    local entries = M.legend(norm, rows_now)
    w.set_legend(entries, M.drop_order(entries))
    local cw, ch = w.size()
    if ch ~= rows_now then
      entries = M.legend(norm, ch)
      w.set_legend(entries, M.drop_order(entries))
      cw, ch = w.size()
    end
    -- a window too small to draw publishes no legend (the host drew "window too small" and no keys)
    if cw < M.MIN_SIZE.w or ch < M.MIN_SIZE.h then
      w.set_legend {}
    end
    if st.page ~= ch then
      st = M.reduce(st, { type = "page", rows = ch })
      ctl.state = st
    end
    local view = M.render(st, { w = cw, h = ch }, tokens())
    rows.paint(f.buf, NS, view.rows, tokens())
    if vim.api.nvim_win_is_valid(f.win) then
      pcall(vim.api.nvim_win_set_cursor, f.win, { 1, 0 })
    end
    ctl.view = view
  end
  ctl.redraw = redraw
  function ctl.key(name)
    local s2, effect = M.reduce(st, { type = "key", key = name })
    st = s2
    ctl.state = st
    if effect and effect.type == "choice" then
      hooks.on_choice(effect.choice.key)
    elseif effect and effect.type == "quit" then
      hooks.on_quit()
    else
      redraw()
    end
  end
  redraw()
  -- the cursor is hidden: the band, not the cursor, shows the selection
  require("popup.ui.cursor").hide(f.win)
  flags.hidden = true
  require("popup.ui.capture").guard_paste()
  flags.guarded = true
  -- keys: dead everywhere, then the live ones over them
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = f.buf, nowait = true, silent = true })
  end
  for _, lhs in ipairs(keys.dead()) do
    map(lhs, "<Nop>")
  end
  local function bind(lhs)
    map(lhs, function()
      ctl.key(M.key_name(vim.api.nvim_replace_termcodes(lhs, true, false, true)))
    end)
  end
  for _, lhs in ipairs { "j", "k", "<Down>", "<Up>", "<CR>", "<Esc>", "q" } do
    bind(lhs)
  end
  for _, c in ipairs(norm.choices) do
    bind(c.key)
    local up = c.key:upper()
    if norm.fold_case and up ~= c.key and vim.fn.strchars(c.key) == 1 then
      bind(up)
    end
  end
  map("<C-c>", "<Nop>")
  -- the window follows the editor's size
  vim.api.nvim_create_autocmd("VimResized", {
    buffer = f.buf,
    callback = function()
      vim.schedule(redraw)
    end,
  })
  -- a new colourscheme repaints
  ctl.unsubscribe = theme.subscribe(function()
    vim.schedule(function()
      theme.resolve()
      redraw()
    end)
  end)
  -- Leaving the window does NOT cancel it: opentui's terminal window stayed open when the cursor went elsewhere (a tab switch, a click,
  -- `nvim_set_current_win`); it ends only by a key, `:q`/`WinClosed`, a replacement or its parent (CONTRACT-behaviour 4).
  vim.api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(f.win),
    once = true,
    callback = function()
      vim.schedule(hooks.on_quit)
    end,
  })
  function ctl.close()
    if ctl.unsubscribe then
      ctl.unsubscribe()
      ctl.unsubscribe = nil
    end
    if flags.hidden then
      require("popup.ui.cursor").restore(f.win)
    end
    require("popup.ui.capture").release_paste()
    w.close()
  end
  function ctl.set_title(text, danger)
    w.set_title(text, danger)
  end
  return ctl
end

--- Open the window for a normalised confirm and wire it. Nothing is left behind when wiring fails (the float, the hidden cursor and
--- the paste guard are undone before the error goes on).
--- @param norm table
--- @param hooks { on_choice: fun(key: string), on_quit: fun() }
--- @return table ctl
function M.open(norm, hooks)
  local window = require "popup.ui.window"
  local ew, eh = M.estimate(norm)
  local w = window.open {
    title = norm.title or "popup",
    danger = norm.danger,
    level = norm.level,
    legend = M.legend(norm, nil),
    width = norm.width or math.min(ew, math.floor(vim.o.columns * 0.92)),
    height = norm.height or math.min(eh, math.floor(vim.o.lines * 0.92)),
    explicit_width = norm.width ~= nil or nil,
    modal = norm.modal,
  }
  local flags = {}
  local ok, ctl = pcall(attach, norm, hooks, w, flags)
  if not ok then
    if flags.guarded then
      require("popup.ui.capture").release_paste()
    end
    if flags.hidden then
      require("popup.ui.cursor").restore(w.float.win)
    end
    pcall(w.close)
    error(ctl, 0)
  end
  return ctl
end

return M
