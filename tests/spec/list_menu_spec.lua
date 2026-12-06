local list_menu = require "popup.list_menu"

local spec = {
  header = { "intro", { text = "careful", level = "warn" } },
  groups = {
    { title = "Installed", items = { { label = "stylua", hint = "keywords: lua", mark = true }, { label = "x" } } },
    { title = "Other", hide_count = true, items = { { label = "y", level = "ok" } } },
  },
  keys = { { key = "<C-q>", desc = "never", fn = function() end } },
  footer = { "free text" },
}

describe("list_menu.build", function()
  local lines, marks, item_rows, items = list_menu.build(spec)

  it("lays out header, groups, legend and footer", function()
    assert.are.same({
      "intro",
      "careful",
      "",
      "Installed (2)",
      "  • " .. list_menu.MARK_ICON .. " stylua (keywords: lua)",
      "  •    x",
      "",
      "Other",
      "  •    y",
      "",
      "  • j/k/↑/↓  move",
      "  • gg/G     first/last",
      "  • ⏎        select",
      "  • <C-q>    never",
      "  • q/Esc    dismiss",
      "",
      "free text",
    }, lines)
  end)

  it("maps items to 1-based rows", function()
    assert.are.same({ 5, 6, 9 }, item_rows)
    assert.are.equal(3, #items)
  end)

  it("colours the header by level and groups by role", function()
    local function find(row, group)
      for _, m in ipairs(marks) do
        if m.row == row and m.hl == group then
          return m
        end
      end
    end
    assert.is_truthy(find(0, "PopupHint"))
    assert.is_truthy(find(1, "PopupWarn"))
    assert.is_truthy(find(3, "PopupGroup"))
    assert.is_truthy(find(8, "PopupOk"))
    assert.is_truthy(find(4, "PopupMark"))
    assert.is_truthy(find(12, "PopupKey"))
  end)

  it("lets the caller rename groups", function()
    local _, m = list_menu.build(vim.tbl_extend("force", spec, { hl = { group = "MyGroup" } }))
    local seen = false
    for _, mark in ipairs(m) do
      seen = seen or mark.hl == "MyGroup"
    end
    assert.is_true(seen)
  end)

  it("frees the dismiss keys when asked", function()
    local l = list_menu.build(vim.tbl_extend("force", spec, { dismiss_keys = {}, footer = {} }))
    assert.are.equal("  • <C-q>    never", l[#l])
  end)
end)

describe("list_menu border_legend", function()
  local spec = {
    title = "T",
    border_legend = true,
    groups = { { title = "G", items = { { id = 1, label = "a" } } } },
    keys = { { key = "x", desc = "reset", fn = function() end } },
  }

  it("keeps the legend out of the rows", function()
    local lines = list_menu.build(spec)
    for _, l in ipairs(lines) do
      assert.is_nil(l:find("dismiss", 1, true))
    end
    local plain = list_menu.build(vim.tbl_extend("force", spec, { border_legend = false }))
    assert.is_true(#plain > #lines)
  end)

  it("builds the one-line border legend with every key", function()
    local chunks, width = list_menu.border_footer(spec)
    local text = ""
    for _, c in ipairs(chunks) do
      text = text .. c[1]
    end
    assert.are.equal(" j/k/↑/↓ move  gg/G first/last  ⏎ select  x reset  q/Esc dismiss ", text)
    assert.are.equal(vim.fn.strdisplaywidth(text), width)
  end)

  it("opens a window at least as wide as the legend, footer in the border", function()
    local h = list_menu.open(spec)
    local _, width = list_menu.border_footer(spec)
    local cfg = vim.api.nvim_win_get_config(h.win)
    assert.is_true(cfg.width >= width)
    assert.is_table(cfg.footer)
    h.close()
  end)
end)

describe("list_menu legend options", function()
  local function join(chunks)
    local t = ""
    for _, c in ipairs(chunks) do
      t = t .. c[1]
    end
    return t
  end
  local function base(extra)
    return vim.tbl_extend("force", {
      title = "T",
      border_legend = true,
      groups = { { title = "G", items = { { id = 1, label = "a" } } } },
      keys = { { key = "x", desc = "reset", fn = function() end } },
    }, extra or {})
  end
  local function text(v)
    if type(v) ~= "table" then
      return v
    end
    return join(v)
  end

  it("announces the options, so a caller can feature-detect them", function()
    assert.is_true(list_menu.LEGEND_OPTIONS)
  end)

  it("separator is used between entries", function()
    local chunks = list_menu.border_footer(base { legend = { separator = " | " } })
    assert.are.equal(" j/k/↑/↓ move | gg/G first/last | ⏎ select | x reset | q/Esc dismiss ", join(chunks))
  end)

  it("icons = false writes key names, in the footer and in the rows", function()
    local chunks = list_menu.border_footer(base { legend = { icons = false } })
    assert.are.equal(" j/k/Up/Down move  gg/G first/last  Enter select  x reset  q/Esc dismiss ", join(chunks))
    local lines = list_menu.build(base { border_legend = false, legend = { icons = false } })
    local found
    for _, l in ipairs(lines) do
      found = found or l:find("Enter", 1, true)
      assert.is_nil(l:find("⏎", 1, true))
    end
    assert.is_truthy(found)
  end)

  it("icons = true (or unset) keeps the icons", function()
    assert.is_truthy(join((list_menu.border_footer(base { legend = { icons = true } }))):find("⏎", 1, true))
    assert.is_truthy(join((list_menu.border_footer(base()))):find("⏎", 1, true))
  end)

  it("position bottom is the footer, as before", function()
    local h = list_menu.open(base { legend = { position = "bottom" } })
    local cfg = vim.api.nvim_win_get_config(h.win)
    assert.is_truthy(text(cfg.footer):find("q/Esc dismiss", 1, true))
    assert.are.equal(" T ", text(cfg.title))
    h.close()
  end)

  it("position top puts the legend after the title and leaves no footer; the window is wide enough", function()
    local spec = base { legend = { position = "top" } }
    local h = list_menu.open(spec)
    local cfg = vim.api.nvim_win_get_config(h.win)
    local title = text(cfg.title)
    assert.is_truthy(title:find(" T ", 1, true))
    assert.is_truthy(title:find("q/Esc dismiss", 1, true), title)
    assert.is_true(title:find(" T ", 1, true) < title:find("⏎ select", 1, true))
    assert.is_true(cfg.footer == nil or cfg.footer == "")
    assert.is_true(cfg.width >= vim.fn.strdisplaywidth(title) - 2)
    h.close()
  end)

  it("position top without border_legend still keeps the legend out of the rows", function()
    local lines = list_menu.build(base { border_legend = false, legend = { position = "top" } })
    for _, l in ipairs(lines) do
      assert.is_nil(l:find("dismiss", 1, true))
    end
  end)

  it("position none shows no legend anywhere", function()
    local spec = base { legend = { position = "none" } }
    for _, l in ipairs(list_menu.build(vim.tbl_extend("force", spec, { border_legend = false }))) do
      assert.is_nil(l:find("dismiss", 1, true))
    end
    local h = list_menu.open(spec)
    local cfg = vim.api.nvim_win_get_config(h.win)
    assert.is_true(cfg.footer == nil or cfg.footer == "")
    assert.is_nil(text(cfg.title):find("dismiss", 1, true))
    h.close()
    local chunks, width = list_menu.border_footer(spec)
    assert.are.same({}, chunks)
    assert.are.equal(0, width)
  end)

  it("title_pos left puts the title at the left; the default stays centred", function()
    local h = list_menu.open(base { title_pos = "left" })
    assert.are.equal("left", vim.api.nvim_win_get_config(h.win).title_pos)
    h.close()
    local h2 = list_menu.open(base())
    assert.are.equal("center", vim.api.nvim_win_get_config(h2.win).title_pos)
    h2.close()
  end)

  it("the separator reaches the open window's footer", function()
    local h = list_menu.open(base { legend = { separator = " | " } })
    assert.is_truthy(text(vim.api.nvim_win_get_config(h.win).footer):find("⏎ select | x reset", 1, true))
    h.close()
  end)

  it("a bad position says which values are allowed", function()
    local ok, err = pcall(list_menu.build, base { legend = { position = "side" } })
    assert.is_false(ok)
    assert.is_truthy(tostring(err):find("bottom, top or none", 1, true))
  end)
end)
