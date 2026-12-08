-- popup.ui.confirm: the pure half (spec validation, size, legend, state machine, rows) against the
-- values opentui.nvim's confirm produced. The cell-for-cell screens are tests/parity/.
local confirm = require "popup.ui.confirm"
local rows = require "popup.ui.rows"

local TOKENS = {
  bg = "#181825",
  fg = "#cdd6f4",
  key = "#94e2d5",
  label = "#cdd6f4",
  danger = "#f38ba8",
  select_bg = "#45475a",
  select_fg = "#cdd6f4",
}
local THEME = { tokens = TOKENS, transparent = false, min_contrast = 4.5 }

local function spec(extra)
  return vim.tbl_extend("force", {
    title = "Run :Gitsigns reset_buffer?",
    danger = true,
    lines = { "Discards every unstaged change.", "Cannot be undone." },
    choices = {
      { key = "y", label = "yes, run it", danger = true },
      { key = "n", label = "no, cancel", default = true },
    },
  }, extra or {})
end

describe("popup.ui.confirm.normalize", function()
  it("names the field path of a bad spec", function()
    local ok, err = pcall(confirm.normalize, { choices = { { key = "y" } } })
    assert.is_false(ok)
    assert.matches("choices%[1%]%.label: expected non%-empty string, got nil", err)
    ok, err = pcall(confirm.normalize, spec { choices = { { key = "j", label = "x" } } })
    assert.matches('choices%[1%]%.key: "j" moves or cancels', err)
    ok, err = pcall(confirm.normalize, spec { bogus = 1 })
    assert.matches("spec%.bogus: unknown field", err)
    ok, err = pcall(confirm.normalize, spec { choices = {} })
    assert.matches("choices: expected a non%-empty list", err)
  end)

  it("makes danger and level the same thing", function()
    assert.equals("danger", confirm.normalize(spec()).level)
    local n = confirm.normalize(spec { danger = false, level = "danger" })
    assert.is_true(n.danger)
    assert.equals("danger", confirm.normalize(spec { danger = false, level = "error" }).level)
    local ok, err = pcall(confirm.normalize, spec { level = "warn" })
    assert.is_false(ok)
    assert.matches('danger = true is level = "danger"', err)
  end)

  it("rejects two defaults and duplicate keys", function()
    local _, err = pcall(
      confirm.normalize,
      spec { choices = { { key = "a", label = "a", default = true }, { key = "b", label = "b", default = true } } }
    )
    assert.matches("only one choice may be the default", err)
    _, err = pcall(confirm.normalize, spec { choices = { { key = "a", label = "a" }, { key = "a", label = "b" } } })
    assert.matches("duplicate key", err)
  end)
end)

--- legend entries as `{ key, desc }` pairs (the priorities have their own test)
local function pairs_of(entries)
  return vim.tbl_map(function(e)
    return { e.key, e.desc }
  end, entries)
end

describe("popup.ui.confirm size, legend and state", function()
  it("sizes the window as opentui.dialog.estimate did (golden 68 x 6)", function()
    local w, h = confirm.estimate(confirm.normalize {
      title = "Run :Gitsigns reset_buffer?",
      danger = true,
      lines = { "Discards every unstaged change in this buffer. Git has no copy", "of them; this cannot be undone." },
      choices = spec().choices,
    })
    assert.same({ 68, 6 }, { w, h })
  end)

  it("lists the choices, the moves, enter and cancel in that order", function()
    local n = confirm.normalize(spec())
    assert.same(
      { { "y", "yes, run it" }, { "n", "no, cancel" }, { "j/k", "move" }, { "enter", "select" }, { "esc/q", "cancel" } },
      pairs_of(confirm.legend(n, nil))
    )
    local q = confirm.normalize(spec { choices = { { key = "q", label = "quit" } } })
    local legend = pairs_of(confirm.legend(q, nil))
    assert.same({ "esc", "cancel" }, legend[#legend])
  end)

  it(
    "drops keys from a legend that does not fit in the reference's order: j/k, then enter, then the choices from the end; cancel never",
    function()
      local n = confirm.normalize(spec())
      assert.same({ "j/k", "enter", "n", "y" }, confirm.drop_order(confirm.legend(n, nil)))
    end
  )

  it("says the window is too small below 20x3, in the host's own colours", function()
    local n = confirm.normalize(spec())
    local view = confirm.render(confirm.init_state(n, 3), { w = 18, h = 3 }, THEME)
    assert.same(
      { "window too small:", "18x3, needs 20x3", "" },
      vim.tbl_map(function(r)
        return (rows.text(r):gsub("%s+$", ""))
      end, view.rows)
    )
    assert.equals("#fbbf24", view.rows[1][1].fg)
    assert.equals("#0f172a", view.rows[1][1].bg)
  end)

  it("starts on the default, moves clamped, answers by key, enter and cancel", function()
    local n = confirm.normalize(spec())
    local st = confirm.init_state(n, 6)
    assert.equals(1, st.cursor)
    st = confirm.reduce(st, { type = "key", key = "j" })
    assert.equals(1, st.cursor)
    st = confirm.reduce(st, { type = "key", key = "k" })
    assert.equals(0, st.cursor)
    local _, e = confirm.reduce(st, { type = "key", key = "return" })
    assert.equals("y", e.choice.key)
    _, e = confirm.reduce(st, { type = "key", key = "n" })
    assert.equals("n", e.choice.key)
    _, e = confirm.reduce(st, { type = "key", key = "escape" })
    assert.equals("quit", e.type)
    _, e = confirm.reduce(st, { type = "key", key = "x" })
    assert.is_nil(e)
  end)

  it("folds a capital to its lowercase choice only with fold_case", function()
    local plain = confirm.init_state(confirm.normalize(spec()), 6)
    assert.is_nil(select(2, confirm.reduce(plain, { type = "key", key = "Y" })))
    local folded = confirm.init_state(confirm.normalize(spec { fold_case = true }), 6)
    assert.equals("y", select(2, confirm.reduce(folded, { type = "key", key = "Y" })).choice.key)
  end)

  it("scrolls the lines instead of moving when they do not fit", function()
    local lines = {}
    for i = 1, 20 do
      lines[i] = "l" .. i
    end
    local n = confirm.normalize(spec { lines = lines })
    local st = confirm.init_state(n, 8)
    st = confirm.reduce(st, { type = "key", key = "j" })
    assert.equals(1, st.scroll)
    assert.equals(1, st.cursor)
    assert.equals("scroll", confirm.legend(n, 8)[3].desc)
  end)
end)

describe("popup.ui.confirm.render", function()
  it("draws the lines, a blank, then a band on the selected choice, exactly w x h", function()
    local n = confirm.normalize(spec())
    local view = confirm.render(confirm.init_state(n, 6), { w = 40, h = 6 }, THEME)
    assert.equals(6, #view.rows)
    for _, r in ipairs(view.rows) do
      assert.equals(40, vim.fn.strdisplaywidth(rows.text(r)))
    end
    assert.same({ 4, 5 }, view.choice_rows)
    assert.equals("  y  yes, run it", rows.text(view.rows[5]):sub(1, 17):gsub("%s+$", ""))
    local sel = view.rows[6]
    assert.equals("select_bg", sel[1].bg)
    assert.equals("select_fg", sel[1].fg)
    assert.equals("danger", view.rows[5][2].fg) -- the destructive choice keeps its colour off the band
  end)

  it("keeps a meaning colour on the band only where it reads", function()
    local n = confirm.normalize(spec())
    local st = confirm.init_state(n, 6)
    st.cursor = 0
    -- red on the grey band is 3.4:1 (below 4.5): the band's own text colour
    assert.equals("select_fg", confirm.render(st, { w = 40, h = 6 }, THEME).rows[5][2].fg)
    -- on a dark band it reads, so it stays red
    local dark = vim.tbl_deep_extend("force", THEME, { tokens = { select_bg = "#11111b" } })
    assert.equals("danger", confirm.render(st, { w = 40, h = 6 }, dark).rows[5][2].fg)
  end)

  it("shows <Space> as space and clips a label with an ellipsis", function()
    assert.equals("space", confirm.shown_key "<Space>")
    assert.equals("Y", confirm.shown_key "Y")
    assert.equals("abcd…", rows.clip("abcdefgh", 5))
  end)
end)
