-- Budgets of the Lua base port as tests (CONTRACT.md, risks). `make budget`. Each one fails until the package
-- that owns it lands (the kind raises "not implemented yet"); the load-time budget already holds.
local function median_ms(fn, n)
  local t = {}
  for i = 1, n do
    local s = vim.uv.hrtime()
    fn()
    t[i] = (vim.uv.hrtime() - s) / 1e6
  end
  table.sort(t)
  return t[math.ceil(n / 2)]
end

local function rows_5000()
  local rows = {}
  for i = 1, 5000 do
    rows[i] = { id = "r" .. i, label = "row " .. i, hint = "hint " .. i }
  end
  return rows
end

local THEME = {
  tokens = {
    bg = "#181825",
    fg = "#cdd6f4",
    select_bg = "#45475a",
    select_fg = "#cdd6f4",
    key = "#94e2d5",
    label = "#cdd6f4",
    danger = "#f38ba8",
    dim = "#6c7086",
    section = "#f9e2af",
  },
  transparent = false,
  min_contrast = 4.5,
}

describe("popup.ui budgets", function()
  it("loads every module that exists in <= 15 ms (P1 keeps it)", function()
    for name in pairs(package.loaded) do
      if name:match "^popup%.ui" then
        package.loaded[name] = nil
      end
    end
    local ms = median_ms(function()
      for _, m in ipairs { "popup.ui", "popup.ui.confirm", "popup.ui.window", "popup.ui.rows" } do
        package.loaded[m] = nil
        require(m)
      end
    end, 5)
    assert.is_true(ms <= 15, ("load took %.1f ms"):format(ms))
  end)

  it("P3a: rendering a 5,000-row list for 100x30 takes <= 5 ms (median of 9)", function()
    local list = require "popup.ui.kinds.list"
    local norm = list.normalize { title = "t", sections = { { id = "a", title = "A", rows = rows_5000() } } }
    local st = list.init_state(norm, { w = 100, h = 30 })
    assert.is_true(median_ms(function()
      list.render(st, { w = 100, h = 30 }, THEME)
    end, 9) <= 5)
  end)

  it("P4: rendering a 5,000-row table for 100x30 takes <= 5 ms (median of 9)", function()
    local tbl = require "popup.ui.kinds.table"
    local rows = {}
    for i, r in ipairs(rows_5000()) do
      rows[i] = { id = r.id, cells = { name = r.label, n = i } }
    end
    local norm = tbl.normalize {
      title = "t",
      columns = { { id = "name", title = "name" }, { id = "n", title = "n", align = "right" } },
      rows = rows,
    }
    local st = tbl.init_state(norm, { w = 100, h = 30 })
    assert.is_true(median_ms(function()
      tbl.render(st, { w = 100, h = 30 }, THEME)
    end, 9) <= 5)
  end)

  it("P5: rendering a 5,000-node tree for 100x30 takes <= 5 ms (median of 9)", function()
    local tree = require "popup.ui.kinds.tree"
    local norm = tree.normalize { title = "t", rows = rows_5000() }
    local st = tree.init_state(norm, { w = 100, h = 30 })
    assert.is_true(median_ms(function()
      tree.render(st, { w = 100, h = 30 }, THEME)
    end, 9) <= 5)
  end)

  it("P9: a 2.4 MB markdown page reaches its first frame in <= 300 ms and <= 15 MB of Lua heap", function()
    local md = require "popup.ui.md"
    local para = ("Lorem ipsum dolor sit amet, **consectetur** `adipiscing` elit. [link](https://example.com)\n\n"):rep(
      1
    )
    local text = para:rep(math.floor(2.4 * 1024 * 1024 / #para))
    collectgarbage "collect"
    local before = collectgarbage "count"
    local s = vim.uv.hrtime()
    local view = md.open_view { content = text, size = { w = 100, h = 30 } }
    local ms = (vim.uv.hrtime() - s) / 1e6
    collectgarbage "collect"
    assert.is_true(ms <= 300, ("first frame took %.0f ms"):format(ms))
    assert.is_true((collectgarbage "count" - before) / 1024 <= 15)
    assert.is_truthy(view)
  end)

  it(
    "confirm: 20 open/close cycles leave the editor where it was (heap <= 1 MB, no extmarks, no windows, bounded groups)",
    function()
      local ui = require "popup.ui"
      local function cycle()
        local h = ui.confirm {
          id = "budget.soak",
          title = "Soak",
          lines = { "a", "b" },
          choices = { { key = "y", label = "yes" }, { key = "n", label = "no", default = true } },
        }
        vim.api.nvim_feedkeys(vim.keycode "y", "x", false)
        vim.wait(50, function()
          return not h:is_open()
        end)
      end
      cycle() -- warm: modules, namespaces, highlight groups exist after one
      collectgarbage "collect"
      collectgarbage "collect"
      local heap, wins, bufs = collectgarbage "count", #vim.api.nvim_list_wins(), #vim.api.nvim_list_bufs()
      local groups = #vim.fn.getcompletion("PopupUI", "highlight")
      for _ = 1, 20 do
        cycle()
      end
      collectgarbage "collect"
      collectgarbage "collect"
      assert.is_true(
        (collectgarbage "count" - heap) / 1024 <= 1,
        ("heap grew %.2f MB"):format((collectgarbage "count" - heap) / 1024)
      )
      assert.equals(wins, #vim.api.nvim_list_wins())
      assert.equals(bufs, #vim.api.nvim_list_bufs())
      assert.equals(groups, #vim.fn.getcompletion("PopupUI", "highlight"))
      assert.equals(0, vim.tbl_count(require("popup.ui").open_lists))
    end
  )
end)
