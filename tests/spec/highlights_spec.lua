local hl = require "popup.highlights"
local color = require "popup.color"

local function reader(map)
  return function(group, attr)
    local g = map[group]
    return g and g[attr]
  end
end

local function int(hex)
  return tonumber(hex:sub(2), 16)
end

-- base46 one_light as measured: grey border row, light body.
local one_light = {
  Normal = { fg = int "#383a42", bg = int "#fafafa" },
  NormalFloat = { fg = int "#383a42", bg = int "#fafafa" },
  FloatBorder = { fg = int "#383a42", bg = int "#b7b7b8" },
  Title = { fg = int "#8a8a92" },
  Special = { fg = int "#9a9aa2" },
  Comment = { fg = int "#8a8a92" },
}

describe("highlights.compute", function()
  it("derives a colour for a title that fails on the border row, keeping 4.5", function()
    local out = hl.compute(reader(one_light), { background = "light" })
    assert.is_truthy(out.PopupTitle)
    assert.is_true(color.contrast(out.PopupTitle, "#b7b7b8") >= 4.5)
  end)

  it("guards the key against border and body", function()
    local out = hl.compute(reader(one_light), { background = "light" })
    assert.is_truthy(out.PopupKey)
    assert.is_true(color.contrast(out.PopupKey, "#b7b7b8") >= 4.5)
    assert.is_true(color.contrast(out.PopupKey, "#fafafa") >= 4.5)
    assert.is_truthy(out.PopupFooter)
    assert.is_true(color.contrast(out.PopupFooter, "#b7b7b8") >= 4.5)
  end)

  it("keeps hue: the derived colour moves toward the text colour, not to grey", function()
    local m = vim.deepcopy(one_light)
    m.Title = { fg = int "#c04040" }
    local out = hl.compute(reader(m), { background = "light" })
    local r, g, b = color.parse(out.PopupTitle)
    assert.is_true(r > g and r > b)
  end)

  it("leaves groups that already pass alone", function()
    local m = {
      Normal = { fg = int "#ffffff", bg = int "#101010" },
      Title = { fg = int "#ffffff" },
      Special = { fg = int "#ffffff" },
      Comment = { fg = int "#dddddd" },
    }
    assert.are.same({}, hl.compute(reader(m), { background = "dark" }))
  end)

  it("falls back to NormalFloat then Normal when the border has no background", function()
    local m = {
      Normal = { fg = int "#ffffff", bg = int "#ffffff" },
      Title = { fg = int "#eeeeee" },
      Special = { fg = int "#eeeeee" },
      Comment = { fg = int "#eeeeee" },
    }
    local out = hl.compute(reader(m), { background = "light" })
    assert.is_true(color.contrast(out.PopupTitle, "#ffffff") >= 4.5)
  end)

  it("skips groups the caller marks explicit", function()
    local out = hl.compute(reader(one_light), {
      background = "light",
      skip = function(n)
        return n == "PopupTitle"
      end,
    })
    assert.is_nil(out.PopupTitle)
    assert.is_truthy(out.PopupKey)
  end)
end)

describe("highlights.apply", function()
  local function get(name)
    return vim.api.nvim_get_hl(0, { name = name, link = true })
  end

  before_each(function()
    vim.cmd "hi clear"
    vim.o.background = "light"
    for g, a in pairs(one_light) do
      vim.api.nvim_set_hl(0, g, { fg = a.fg, bg = a.bg })
    end
    vim.api.nvim_set_hl(0, "FloatBorder", { fg = int "#383a42", bg = int "#b7b7b8" })
    vim.api.nvim_set_hl(0, "NormalFloat", { fg = int "#383a42", bg = int "#fafafa" })
  end)

  it("links failing groups to a derived group and passing ones to their default", function()
    hl.apply()
    assert.are.equal("PopupTitleGuard", get("PopupTitle").link)
    local fg = vim.api.nvim_get_hl(0, { name = "PopupTitle", link = false }).fg
    assert.is_true(color.contrast(color.from_int(fg), "#b7b7b8") >= 4.5)
    vim.api.nvim_set_hl(0, "Title", { fg = int "#000000" })
    hl.apply()
    assert.are.equal("Title", get("PopupTitle").link)
  end)

  it("never touches a group the user set", function()
    vim.api.nvim_set_hl(0, "PopupTitle", { fg = int "#aaaaaa" })
    hl.apply()
    local h = get "PopupTitle"
    assert.is_nil(h.link)
    assert.are.equal(int "#aaaaaa", h.fg)
  end)

  it("recomputes on ColorScheme and on a theme reload event", function()
    hl.apply()
    vim.api.nvim_set_hl(0, "Title", { fg = int "#000000" })
    vim.api.nvim_exec_autocmds("User", { pattern = "Base46Reload" })
    assert.are.equal("Title", get("PopupTitle").link)
    vim.api.nvim_set_hl(0, "Title", { fg = int "#c0c0c0" })
    vim.api.nvim_exec_autocmds("User", { pattern = "NvThemeReload" })
    assert.are.equal("PopupTitleGuard", get("PopupTitle").link)
    vim.api.nvim_set_hl(0, "Title", { fg = int "#000000" })
    vim.api.nvim_exec_autocmds("ColorScheme", {})
    assert.are.equal("Title", get("PopupTitle").link)
  end)
end)
