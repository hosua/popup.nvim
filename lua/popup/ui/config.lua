--- Defaults of popup.ui: the numbers and switches the component library reads. `popup.setup{ ui = {...} }`
--- or `require("popup.ui.config").setup(opts)` overrides them. Values are the ones opentui.nvim shipped,
--- so a window looks the same after the swap.
local M = {}

M.defaults = {
  --- Size of an app-sized window, as a share of the editor (<= 1) or in cells.
  float = { width = 0.92, height = 0.92 },
  ui = {
    --- Smallest contrast ratio of text, key and description colours against the window
    --- background; below it they are blended toward the text colour. 0 turns the guard off.
    min_contrast = 4.5,
  },
  legend = {
    --- "bottom": in the bottom border. "top": in the top border after the title. "none": no legend.
    position = "bottom",
    separator = "  ",
    --- Keys as icons (⏎ ␣ ⇥ ⌫) instead of names (Enter Space Tab BS).
    icons = true,
  },
  rules = {
    legend_position = "bottom",
    icons = true,
    contrast_guard = true,
    danger_confirm = true,
    centered_title = true,
    meaning_colors = true,
  },
  --- Level glyphs of notice, toast and confirm; "" draws none.
  icons = { warn = "⚠", danger = "✖", info = "", ok = "" },
}

local resolved

--- @param opts table|nil
--- @return table
function M.setup(opts)
  resolved = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  return resolved
end

--- @return table
function M.get()
  return resolved or M.setup()
end

return M
