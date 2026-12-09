--- Rows of styled text: the Lua twin of ts/src/lib/rows.ts and ui/common.ts (`bandRow`, `padRows`).
--- A row is a list of segments `{ t, fg?, bg?, bold?, italic?, underline?, meaning? }`; `fg` and `bg`
--- are theme TOKEN names (`danger`, `key`, `select_bg`, ...) or `#rrggbb` literals. `paint` turns rows
--- into buffer lines and extmarks whose highlight groups are named after the tokens and are redefined
--- on every theme resolve, so a colourscheme change reaches open windows.
local color = require "popup.ui.color"

local M = {}

local dw = vim.fn.strdisplaywidth

--- @class PopupUISeg
--- @field t string
--- @field fg string|nil
--- @field bg string|nil
--- @field bold boolean|nil
--- @field italic boolean|nil
--- @field underline boolean|nil
--- @field meaning boolean|nil

--- Cut `text` to `w` cells, ending in "…" when something was dropped.
--- @param text string
--- @param w integer
--- @return string
function M.clip(text, w)
  if w <= 0 then
    return ""
  end
  if dw(text) <= w then
    return text
  end
  local out = ""
  for _, ch in ipairs(vim.fn.split(text, "\\zs")) do
    if dw(out .. ch) > w - 1 then
      break
    end
    out = out .. ch
  end
  return out .. "…"
end

--- Fit a row to exactly `w` cells: clip, then pad with `bg`.
--- @param row PopupUISeg[]
--- @param w integer
--- @param bg string|nil
--- @return PopupUISeg[]
function M.fit(row, w, bg)
  local out, used = {}, 0
  for _, seg in ipairs(row) do
    local room = w - used
    if room <= 0 then
      break
    end
    local text = dw(seg.t) > room and M.clip(seg.t, room) or seg.t
    out[#out + 1] = vim.tbl_extend("force", seg, { t = text })
    used = used + dw(text)
  end
  if used < w then
    out[#out + 1] = { t = (" "):rep(w - used), bg = bg }
  end
  return out
end

--- The background of the page: nil on a transparent theme.
--- @param theme table
--- @return string|nil
local function bg_of(theme)
  return (not theme.transparent) and "bg" or nil
end

local function hex(theme, name)
  if name:sub(1, 1) == "#" then
    return name
  end
  return theme.tokens[name]
end

--- A row as a list or a selection band: every segment gets a foreground, the band a background.
--- A `meaning` colour is kept on the band only where it still reads (contrast >= min_contrast).
--- @param row PopupUISeg[]
--- @param selected boolean
--- @param w integer
--- @param theme table { tokens, transparent, min_contrast }
--- @return PopupUISeg[]
function M.band(row, selected, w, theme)
  local bg = bg_of(theme)
  local out = {}
  if not selected then
    for i, s in ipairs(row) do
      out[i] = vim.tbl_extend("force", s, { fg = s.fg or "fg", meaning = nil })
    end
    return M.fit(out, w, bg)
  end
  local sel = theme.tokens.select_bg
  for i, s in ipairs(row) do
    local keep = s.meaning and s.fg ~= nil and color.contrast(hex(theme, s.fg), sel) >= theme.min_contrast
    out[i] = vim.tbl_extend("force", s, { fg = keep and s.fg or "select_fg", meaning = nil })
  end
  out = M.fit(out, w, "select_bg")
  for _, s in ipairs(out) do
    s.fg = s.fg or "select_fg"
    s.bg = "select_bg"
  end
  return out
end

--- The first `h` rows, padded with blank rows to `h`, each `w` cells wide.
--- @param rows PopupUISeg[][]
--- @param w integer
--- @param h integer
--- @param theme table
--- @return PopupUISeg[][]
function M.pad(rows, w, h, theme)
  local out = {}
  for i = 1, math.min(#rows, h) do
    out[i] = M.fit(rows[i], w, bg_of(theme))
  end
  while #out < h do
    out[#out + 1] = M.fit({}, w, bg_of(theme))
  end
  return out
end

--- What a window shows when it is smaller than it can be drawn: `window too small: WxH, needs WxH`, word-wrapped, in the TS host's
--- fixed palette (`C.warn` #fbbf24 on `C.page` #0f172a: not theme tokens, as in ts/src/lib/ui.tsx `TooSmall`).
--- @param size { w: integer, h: integer }
--- @param min { w: integer, h: integer }
--- @return PopupUISeg[][]
function M.too_small(size, min)
  local text = ("window too small: %dx%d, needs %dx%d"):format(size.w, size.h, min.w, min.h)
  local lines, line = {}, ""
  for word in text:gmatch "%S+" do
    if line ~= "" and dw(line .. " " .. word) > size.w then
      lines[#lines + 1] = line
      line = word
    else
      line = line == "" and word or (line .. " " .. word)
    end
  end
  lines[#lines + 1] = line
  local out = {}
  for y = 1, size.h do
    local row = lines[y] and { { t = lines[y], fg = "#fbbf24", bg = "#0f172a" } } or {}
    out[y] = M.fit(row, size.w, "#0f172a")
  end
  return out
end

--- @param row PopupUISeg[]
--- @return string
function M.text(row)
  local t = {}
  for i, s in ipairs(row) do
    t[i] = s.t
  end
  return table.concat(t)
end

-- ---------------------------------------------------------------------------------- highlight groups
--- group name -> { fg, bg, bold, italic, underline } (token names); redefined by `refresh`
local registry = {}
local literal = {}

--- How many literal-colour groups are kept (oldest evicted first).
M.MAX_LITERAL = 128

local function sane(s)
  return (s:gsub("^#", "x"):gsub("[^%w]", "_"))
end

local function define(name, spec, theme)
  local attrs = { bold = spec.bold or nil, italic = spec.italic or nil, underline = spec.underline or nil }
  if spec.fg then
    attrs.fg = hex(theme, spec.fg)
  end
  if spec.bg then
    attrs.bg = hex(theme, spec.bg)
  end
  vim.api.nvim_set_hl(0, name, attrs)
end

--- The highlight group of a segment's style, defined on first use; nil when it has none.
--- @param s PopupUISeg
--- @param theme table
--- @return string|nil
function M.group(s, theme)
  local bg = s.bg
  if bg == "bg" then
    bg = nil -- the page: the window's own background (PopupNormal) already is it
  end
  if not (s.fg or bg or s.bold or s.italic or s.underline) then
    return nil
  end
  local name = ("PopupUI_%s_%s_%s%s%s"):format(
    s.fg and sane(s.fg) or "n",
    bg and sane(bg) or "n",
    s.bold and "b" or "",
    s.italic and "i" or "",
    s.underline and "u" or ""
  )
  if not registry[name] then
    registry[name] = { fg = s.fg, bg = bg, bold = s.bold, italic = s.italic, underline = s.underline }
    define(name, registry[name], theme)
    -- token-named groups are bounded (tokens x tokens x 8 attributes); groups with a `#rrggbb` literal (markdown syntax colours) are
    -- kept in an LRU of M.MAX_LITERAL so a long session over many pages cannot grow the highlight table without bound
    if (s.fg and s.fg:sub(1, 1) == "#") or (bg and bg:sub(1, 1) == "#") then
      literal[#literal + 1] = name
      if #literal > M.MAX_LITERAL then
        local old = table.remove(literal, 1)
        registry[old] = nil
        pcall(vim.api.nvim_set_hl, 0, old, {})
      end
    end
  end
  return name
end

--- Redefine every body group from new tokens (called by popup.ui.theme on each resolve).
--- @param r table the theme result
function M.refresh(r)
  local theme = { tokens = r.tokens, transparent = r.transparent }
  for name, spec in pairs(registry) do
    define(name, spec, theme)
  end
end

--- Put rows into a buffer: lines, and one extmark per styled segment.
--- @param buf integer
--- @param ns integer
--- @param rows PopupUISeg[][]
--- @param theme table
function M.paint(buf, ns, rows, theme)
  local lines = {}
  for i, row in ipairs(rows) do
    lines[i] = M.text(row)
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for i, row in ipairs(rows) do
    local col = 0
    for _, s in ipairs(row) do
      local group = M.group(s, theme)
      if group and s.t ~= "" then
        vim.api.nvim_buf_set_extmark(buf, ns, i - 1, col, { end_col = col + #s.t, hl_group = group, priority = 200 })
      end
      col = col + #s.t
    end
  end
end

return M
