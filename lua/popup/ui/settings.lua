--- The switches popup.ui draws by (`rules` of popup.ui.config). opentui.nvim also saved them from a
--- settings window; that file is not read here (the config package decides whether the window returns).
local M = {}

--- @return table
function M.get()
  local cfg = require("popup.ui.config").get()
  local r = vim.deepcopy(cfg.rules)
  -- `legend = { position, icons }` is the older spelling and wins over the rules
  if cfg.legend.position ~= require("popup.ui.config").defaults.legend.position then
    r.legend_position = cfg.legend.position
  end
  if cfg.legend.icons ~= require("popup.ui.config").defaults.legend.icons then
    r.icons = cfg.legend.icons
  end
  return r
end

--- @param id string
function M.rule(id)
  return M.get()[id]
end

--- @return { position: string, icons: boolean }
function M.legend()
  local r = M.get()
  return { position = r.legend_position, icons = r.icons }
end

--- The contrast the guard enforces: `ui.min_contrast`, or 0 with `contrast_guard` off.
--- @return number
function M.min_contrast()
  if M.rule "contrast_guard" == false then
    return 0
  end
  return require("popup.ui.config").get().ui.min_contrast
end

--- @return "center"|"left"
function M.title_pos()
  return M.rule "centered_title" == false and "left" or "center"
end

function M.asks_danger()
  return M.rule "danger_confirm" ~= false
end

--- Kept for call sites ported from opentui.nvim: nothing is cached here.
function M.invalidate() end

return M
