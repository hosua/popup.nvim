--- Neovim key notation (`<Space>`, `<C-x>`, `x`) as the TUI names keys, and as the legend shows
--- them. Pure. The TypeScript twin is `fromNvimKey` in ts/src/lib/keys.ts.
local M = {}

local NAMES = {
  cr = "return",
  enter = "return",
  esc = "escape",
  space = "space",
  tab = "tab",
  bs = "backspace",
  up = "up",
  down = "down",
  left = "left",
  right = "right",
  ["s-tab"] = "S-tab",
  ["s-down"] = "S-down",
  ["s-up"] = "S-up",
}

--- Keys the window owns (standard navigation). A plugin key on one of these is rejected.
--- `<Space>` is only reserved when the list has `multi`.
M.RESERVED = {
  "j",
  "k",
  "J",
  "K",
  "l",
  "h",
  "g",
  "G",
  "z",
  "/",
  "n",
  "N",
  "q",
  "<CR>",
  "<Tab>",
  "<Esc>",
  "<C-d>",
  "<C-u>",
  "<Down>",
  "<Up>",
}

--- @param key string
--- @return string|nil name the TUI's key name, nil when the notation is not supported
function M.to_tui(key)
  local inner = type(key) == "string" and key:match "^<(.+)>$"
  if not inner then
    if type(key) == "string" and vim.fn.strchars(key) == 1 and key > " " then
      return key
    end
    return nil
  end
  local ctrl = inner:match "^[Cc]%-(.)$"
  if ctrl then
    return "C-" .. ctrl:lower()
  end
  -- Alt: `<A-x>` or `<M-x>`, a letter keeps its case (`<A-X>` is Alt+Shift+x); `<A-CR>`, `<A-Tab>` …
  local alt = inner:match "^[AaMm]%-(.+)$"
  if alt then
    if vim.fn.strchars(alt) == 1 then
      return alt > " " and "A-" .. alt or nil
    end
    local named = NAMES[alt:lower()]
    return named and named ~= "escape" and "A-" .. named or nil
  end
  return NAMES[inner:lower()]
end

local ICONS = {
  ["return"] = "⏎",
  space = "␣",
  tab = "⇥",
  backspace = "⌫",
  ["S-down"] = "⇧↓",
  ["S-up"] = "⇧↑",
  up = "↑",
  down = "↓",
  left = "←",
  right = "→",
  escape = "esc",
}

--- The key as a legend shows it: icons for Enter, Space, Tab, Backspace and the arrows, text
--- otherwise (`<C-x>` stays `<C-x>`).
--- @param key string Neovim notation
--- @return string
function M.icon(key)
  local name = M.to_tui(key)
  if key:match "^<[sS]%-[cC][rR]>$" then
    return "⇧⏎"
  end
  if name and ICONS[name] then
    return ICONS[name]
  end
  if name and (name:match "^C%-" or name:match "^A%-") then
    return ("<%s>"):format(name)
  end
  return key
end

--- The core's own keys a spec may hand to the plugin with `free_keys`: `p` (the preview toggle) and
--- `g` (the `gg` prefix; `G` stays) and `<Tab>` (the fold on ⇥; `za` stays).
M.FREEABLE = { "p", "g", "<Tab>" }

--- Keys a table owns, a tree owns, and the extra ones the preview pane and the tab strip take.
M.RESERVED_BY_KIND = {
  list = M.RESERVED,
  table = { "j", "k", "g", "G", "/", "n", "N", "q", "s", "S", "<CR>", "<Esc>", "<C-d>", "<C-u>", "<Down>", "<Up>" },
  tree = {
    "j",
    "k",
    "J",
    "K",
    "l",
    "h",
    "g",
    "G",
    "z",
    "/",
    "n",
    "N",
    "q",
    "<CR>",
    "<Tab>",
    "<Esc>",
    "<C-d>",
    "<C-u>",
    "<Down>",
    "<Up>",
  },
}
--- The other modals. A confirm owns what moves its choices and cancels; an input and a form are
--- typed into, so a plugin key there must be a chord (`<C-x>`, `<A-x>`: see M.chord); a notice owns
--- `q` and `Esc`; an app takes any key (it is TypeScript and reads its own).
M.RESERVED_BY_KIND.notice = { "q", "<Esc>" }
M.RESERVED_BY_KIND.confirm = { "j", "k", "<CR>", "<Esc>", "<Down>", "<Up>" }
M.RESERVED_BY_KIND.input = { "<CR>", "<Esc>", "<Tab>", "<S-Tab>", "<BS>", "<Up>", "<Down>", "<Left>", "<Right>" }
M.RESERVED_BY_KIND.form =
  { "j", "k", "h", "l", "q", "<CR>", "<Space>", "<Esc>", "<Down>", "<Up>", "<Left>", "<Right>", "<C-s>" }
M.RESERVED_BY_KIND.app = {}
--- Kinds with no counts: digits are free keys there.
M.NO_COUNT = { notice = true, confirm = true, input = true, form = true, app = true }
--- Kinds typed into: a plugin key must be a chord, or the key would be text.
M.CHORD_ONLY = { input = true, form = true }

--- Whether `key` (Neovim notation) is a chord: Ctrl or Alt plus a key.
--- @param key string
--- @return boolean
function M.chord(key)
  local name = M.to_tui(key)
  return name ~= nil and (name:match "^C%-" ~= nil or name:match "^A%-" ~= nil)
end

M.RESERVED_PREVIEW = { "p", "<C-f>", "<C-b>" }
--- A tab strip takes the digits (they pick a tab) and the brackets. A table or tree counts with digits.
M.RESERVED_TABS = { "[", "]", "1", "2", "3", "4", "5", "6", "7", "8", "9" }
M.RESERVED_COUNT = { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" }

local function matches(list, key, norm)
  for _, r in ipairs(list) do
    if r == key or (norm and M.to_tui(r) == norm) then
      return true
    end
  end
  return false
end

--- @param key string Neovim notation
--- @param multi boolean
--- @return boolean
function M.is_reserved(key, multi)
  return M.is_reserved_in(key, { kind = "list", multi = multi })
end

--- Whether a plugin key collides with the window's own keys.
--- @param key string Neovim notation
--- @param o { kind: string|nil, multi: boolean|nil, preview: boolean|nil, tabbed: boolean|nil }
--- @return boolean
function M.is_reserved_in(key, o)
  local norm = M.to_tui(key)
  local kind = o.kind or "list"
  -- a key the spec handed over (`free_keys`) is the plugin's
  for _, f in ipairs(o.free or {}) do
    if norm == f or norm == "tab" and f == "<Tab>" then
      return false
    end
  end
  if matches(M.RESERVED_BY_KIND[kind] or M.RESERVED, key, norm) then
    return true
  end
  if o.multi and norm == "space" then
    return true
  end
  if o.preview and matches(M.RESERVED_PREVIEW, key, norm) then
    return true
  end
  if kind ~= "list" and not M.NO_COUNT[kind] and matches(M.RESERVED_COUNT, key, norm) then
    return true
  end
  return (o.tabbed and matches(M.RESERVED_TABS, key, norm)) or false
end

--- Every key a terminal can send, as Neovim names it: the keys a window must swallow because the terminal window it
--- replaces swallowed them all. Data, not a hand-kept list: `keys.dead()` is what `capture.lua` maps to `<Nop>`; the harness
--- `keymatrix` step presses each of these (tmux names) and fails when a user mapping fires or anything changes.
local function dead_list()
  local out = {}
  local function add(lhs)
    out[#out + 1] = lhs
  end
  for c = 33, 126 do
    local ch = string.char(c)
    add(ch == "<" and "<lt>" or ch == "|" and "<Bar>" or ch)
  end
  for _, k in ipairs {
    "Space",
    "Tab",
    "S-Tab",
    "C-Tab",
    "M-Tab",
    "BS",
    "S-BS",
    "C-BS",
    "M-BS",
    "Del",
    "Insert",
    "Home",
    "End",
    "PageUp",
    "PageDown",
    "Help",
    "Undo",
    "NL",
    "M-CR",
    "M-Esc",
  } do
    add("<" .. k .. ">")
  end
  for _, d in ipairs { "Left", "Right", "Up", "Down" } do
    for _, p in ipairs { "", "S-", "C-", "M-", "C-S-", "M-S-", "C-M-" } do
      if p ~= "" or d == "Left" or d == "Right" then
        add("<" .. p .. d .. ">")
      end
    end
  end
  for _, k in ipairs {
    "kEnter",
    "kPlus",
    "kMinus",
    "kMultiply",
    "kDivide",
    "kPoint",
    "kComma",
    "kEqual",
    "kHome",
    "kEnd",
    "kPageUp",
    "kPageDown",
    "kUp",
    "kDown",
    "kLeft",
    "kRight",
    "kOrigin",
    "kDel",
  } do
    add("<" .. k .. ">")
  end
  for i = 0, 9 do
    add("<k" .. i .. ">")
  end
  for i = 1, 37 do
    for _, p in ipairs { "", "S-", "C-", "M-" } do
      add("<" .. p .. "F" .. i .. ">")
    end
  end
  for c = string.byte "a", string.byte "z" do
    local l = string.char(c)
    add("<C-" .. l .. ">")
    add("<M-" .. l .. ">")
    add("<M-" .. l:upper() .. ">")
  end
  for c = 48, 57 do
    add("<M-" .. string.char(c) .. ">")
  end
  for _, p in ipairs { "\\", "]", "^", "_", "@", "Space", "[" } do
    add("<C-" .. p .. ">")
  end
  for _, p in ipairs { "`", "-", "=", "[", "]", ";", "'", ",", ".", "/", "\\" } do
    add("<M-" .. p .. ">")
  end
  for _, b in ipairs { "Left", "Middle", "Right", "X1", "X2" } do
    for _, suffix in ipairs { "Mouse", "Drag", "Release" } do
      if not (b:match "^X" and suffix ~= "Mouse") then
        add("<" .. b .. suffix .. ">")
      end
    end
  end
  for n = 2, 4 do
    for _, b in ipairs { "Left", "Middle", "Right" } do
      add("<" .. n .. "-" .. b .. "Mouse>")
    end
  end
  for _, d in ipairs { "Up", "Down", "Left", "Right" } do
    for _, p in ipairs { "", "S-", "C-", "M-" } do
      add("<" .. p .. "ScrollWheel" .. d .. ">")
    end
  end
  add "<Drop>"
  return out
end

local dead
--- @return string[] lhs of every key the window maps to `<Nop>` (generated once)
function M.dead()
  dead = dead or dead_list()
  return dead
end

return M
