-- apply() runs on every float and toast: when nothing it depends on changed it must stay cheap, and
-- it must still follow a theme change, with or without a ColorScheme event.
local hl = require "popup.highlights"

local function bg(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false }).bg
end

describe("highlights.apply cache", function()
  before_each(function()
    vim.api.nvim_set_hl(0, "Normal", { fg = 0xdddddd, bg = 0x101010 })
    hl.apply(true)
  end)

  it("allocates under 10K per unchanged call", function()
    hl.apply()
    collectgarbage "collect"
    collectgarbage "stop"
    local before = collectgarbage "count"
    for _ = 1, 50 do
      hl.apply()
    end
    local per_call = (collectgarbage "count" - before) / 50
    collectgarbage "restart"
    assert.is_true(per_call < 10, ("%.1f K per call"):format(per_call))
  end)

  it("follows a colour change that fires no ColorScheme", function()
    vim.api.nvim_set_hl(0, "PmenuSel", { bg = 0x123456 })
    hl.apply()
    assert.are.equal(0x123456, bg "PopupSelect")
    vim.api.nvim_set_hl(0, "PmenuSel", { bg = 0x654321 })
    hl.apply()
    assert.are.equal(0x654321, bg "PopupSelect")
  end)

  it("guards like a forced apply when Normal changes", function()
    vim.api.nvim_set_hl(0, "Normal", { fg = 0x202020, bg = 0xf0f0f0 })
    vim.api.nvim_set_hl(0, "NormalFloat", { bg = 0xf0f0f0 })
    vim.api.nvim_set_hl(0, "FloatBorder", { bg = 0xf0f0f0 })
    vim.api.nvim_set_hl(0, "Special", { fg = 0xf2f2f2 })
    hl.apply()
    local cached = vim.api.nvim_get_hl(0, { name = "PopupKey", link = false }).fg
    hl.apply(true)
    assert.are.equal(vim.api.nvim_get_hl(0, { name = "PopupKey", link = false }).fg, cached)
    assert.are_not.equal(0xf2f2f2, cached)
  end)

  it("ColorScheme redoes the work", function()
    vim.api.nvim_set_hl(0, "PmenuSel", { bg = 0x0a0b0c })
    vim.api.nvim_exec_autocmds("ColorScheme", {})
    assert.are.equal(0x0a0b0c, bg "PopupSelect")
  end)
end)
