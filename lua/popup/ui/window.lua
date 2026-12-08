--- The window every popup.ui component is drawn in: a float with a centred title in the top border
--- and the key legend in the bottom border, sized to its content, widened to its legend, re-laid out
--- on VimResized. This is `opentui.term.open` without the job: the chrome was always Lua, so it is
--- ported as it was. A component paints its body into `ctl.float.buf` (see popup.ui.rows).
local float = require "popup.float"
local geometry = require "popup.geometry"
local legend_style = require "popup.ui.legend_style"
local levels = require "popup.ui.levels"
local settings = require "popup.ui.settings"

local M = {}

local legend_hl = { key_hl = "PopupUILegendKey", desc_hl = "PopupUILegendDesc" }

--- @class PopupUIWindow
--- @field float PopupFloat
--- @field set_legend fun(items: table[], drop: string[]|nil) `{ key, desc }` pairs or `{ key =, desc = }`
--- @field set_title fun(text: string|nil, danger: boolean|nil) nil keeps the value
--- @field resize fun(width: integer, height: integer) inner size in cells
--- @field size fun(): integer, integer inner width and height
--- @field close fun() close the float (safe to call twice)
--- @field refresh fun() lay the borders out again

--- `position` ("right", "left", "bottom") pins the float to an edge (see popup.ui.placement) and `size`
--- is its width or height; `modal = false` opens it without taking the cursor.
--- @param opts { title: string|nil, danger: boolean|nil, level: string|nil, legend: table[]|nil, width: number|nil, height: number|nil, explicit_width: boolean|nil, position: string|nil, size: number|nil, modal: boolean|nil, zindex: integer|nil, relative_win: integer|nil }
--- @return PopupUIWindow
function M.open(opts)
  local cfg = require("popup.ui.config").get()
  local theme = require "popup.ui.theme"
  local level = levels.resolve(opts.level) or (opts.danger and "danger" or nil)
  local base_level = level
  local title_text = opts.title
  local entries = opts.legend
  local function titled()
    return " " .. levels.titled(title_text, level) .. " "
  end
  local title = titled()
  local drop = nil
  local want_w, want_h = opts.width, opts.height
  local placement = require "popup.ui.placement"
  local axis = placement.axis(opts.position)
  local fixed_w = opts.explicit_width == true or axis ~= nil
  local modal = opts.modal ~= false
  local placed_size = opts.size

  local function rect()
    if axis then
      return placement.rect(opts.position, placed_size, geometry.env())
    end
    local r = geometry.fractional(geometry.env(), want_w or cfg.float.width, want_h or cfg.float.height)
    if entries and not fixed_w and legend_style.get().position ~= "none" then
      local legend_w = legend_style.width(legend_style.entries(entries))
      if legend_style.get().position == "top" then
        legend_w = legend_w + vim.fn.strdisplaywidth(title)
      end
      if r.width < legend_w + 2 then
        r.width = math.min(legend_w + 2, vim.o.columns - 2)
        r.col = math.max(0, math.floor((vim.o.columns - r.width - 2) / 2))
      end
    end
    return r
  end
  local function borders(width)
    local styled = entries and legend_style.entries(entries) or nil
    return legend_style.border(
      title,
      styled,
      width,
      { key_hl = legend_hl.key_hl, desc_hl = legend_hl.desc_hl, drop = drop }
    )
  end

  local r0 = rect()
  local title0, chunks = borders(r0.width)
  local f = float.open {
    rect = r0,
    title = title0,
    footer = chunks,
    footer_pos = "center",
    title_pos = settings.title_pos(),
    enter = modal,
    zindex = opts.zindex or 60,
    relative_win = opts.relative_win,
    wo = { winfixbuf = true },
    winhl = require("popup.highlights").WINHL .. ",FloatTitle:" .. levels.title_group(level),
  }

  -- the filetype is set with FileType ignored: no ftplugin, LSP attach or user FileType autocmd runs for a UI buffer (CONTRACT-behaviour 10)
  do
    local ei = vim.o.eventignore
    vim.o.eventignore = "FileType"
    vim.bo[f.buf].filetype = "popup-ui"
    vim.o.eventignore = ei
  end
  -- Resolved with the float in place and current, as opentui's host did when it mounted: the reads of `FloatTitle` and
  -- `FloatFooter` then go through the window's winhighlight (`FloatTitle:PopupUITitle...`), not the theme's own groups. That
  -- is what decides whether the contrast guard fires (base46 gives FloatFooter a background the float never shows). Parity depends on it.
  theme.resolve()

  local function refresh()
    if not float.is_open(f) then
      return
    end
    local r = rect()
    local t, foot = borders(r.width)
    float.configure(f, r, t, foot, { footer_pos = "center", title_pos = settings.title_pos() })
  end
  float.on_resize(f, refresh)

  local ctl = { float = f, refresh = refresh }
  function ctl.set_legend(items, new_drop)
    entries = {}
    for i, it in ipairs(items) do
      entries[i] = { it.key or it[1], it.desc or it[2] }
    end
    drop = new_drop
        and vim.tbl_map(function(k)
          return legend_style.key_text(k, legend_style.get().icons)
        end, new_drop)
      or nil
    refresh()
  end
  function ctl.set_title(text, danger_now)
    if text ~= nil then
      title_text = text
    end
    if danger_now ~= nil then
      local next_level = danger_now == true and "danger" or (base_level ~= "danger" and base_level or nil)
      if next_level ~= level then
        level = next_level
        if float.is_open(f) then
          local wh = vim.wo[f.win].winhighlight:gsub("FloatTitle:%w+", "FloatTitle:" .. levels.title_group(level))
          vim.wo[f.win].winhighlight = wh
        end
      end
    end
    title = titled()
    refresh()
  end
  function ctl.resize(width, height)
    if axis then
      placed_size = axis == "width" and width or height
    else
      want_w, want_h = width, height
    end
    refresh()
  end
  function ctl.size()
    if not float.is_open(f) then
      return 80, 24
    end
    return vim.api.nvim_win_get_width(f.win), vim.api.nvim_win_get_height(f.win)
  end
  function ctl.close()
    float.close(f)
  end
  return ctl
end

return M
