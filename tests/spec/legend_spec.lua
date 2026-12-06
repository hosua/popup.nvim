local legend = require "popup.legend"
local hints = require "popup.hints"

describe("legend.key_label", function()
  it("uses icons, never angle-bracket names", function()
    local L = legend.key_label
    assert.are.equal("⏎", L "<CR>")
    assert.are.equal("⏎", L "<Enter>")
    assert.are.equal("␣", L "<Space>")
    assert.are.equal("⇥", L "<Tab>")
    assert.are.equal("⌫", L "<BS>")
    assert.are.equal("⇧⏎", L "<S-CR>")
    assert.are.equal("⇧↓", L "<S-Down>")
    assert.are.equal("⇧↑", L "<S-Up>")
    assert.are.equal("Esc", L "<Esc>")
  end)

  it("keeps other keys as text", function()
    assert.are.equal("<C-q>", legend.key_label "<C-q>")
    assert.are.equal("<A-x>", legend.key_label "<A-x>")
    assert.are.equal("<leader>gd", legend.key_label "<leader>gd")
    assert.are.equal("j/k/↑/↓", legend.key_label "j/k/↑/↓")
    assert.are.equal("/", legend.key_label "/")
  end)

  it("spells each key of a combined form", function()
    assert.are.equal("q/Esc", legend.key_label "q/<Esc>")
    assert.are.equal("⏎/␣", legend.key_label "<CR>/<Space>")
    assert.are.equal("j/k", legend.key_label "j/k")
    assert.are.equal("q/Esc", legend.key_label "q/Esc")
  end)

  it("leaves text containing a slash alone", function()
    local L = legend.key_label
    assert.are.equal("/ Enter, ? Enter", L "/ Enter, ? Enter")
    assert.are.equal("/ n", L "/ n")
    assert.are.equal("a//b", L "a//b")
    assert.are.equal("/", L "/")
    assert.are.equal("gg/G", L "gg/G")
  end)

  it("rewrites tokens next to a slash in place", function()
    assert.are.equal("/⏎", legend.key_label "/<CR>")
    assert.are.equal("⏎/", legend.key_label "<CR>/")
    assert.are.equal("gg/⏎", legend.key_label "gg/<CR>")
  end)

  it("is idempotent", function()
    for _, k in ipairs { "<CR>", "q/<Esc>", "<S-CR>", "<C-x>", "j", "/", "/<CR>", "<CR>/", "a//b", "/ n" } do
      assert.are.equal(legend.key_label(k), legend.key_label(legend.key_label(k)))
    end
  end)
end)

describe("every legend path spells keys the same way", function()
  local function join(chunks)
    local t = ""
    for _, c in ipairs(chunks) do
      t = t .. c[1]
    end
    return t
  end

  it("legend.footer", function()
    local chunks = legend.footer { { "<CR>", "pick" }, { "<S-CR>", "all" }, { "q/<Esc>", "close" } }
    assert.are.equal(" ⏎ pick  ⇧⏎ all  q/Esc close ", join(chunks))
  end)

  it("hints.chunks, hints.text, hints.line", function()
    local h = { { "<Space>", "mark" }, { "q/<Esc>", "close" } }
    assert.are.equal(" ␣ mark  q/Esc close ", join(hints.chunks(h, 80)))
    assert.are.equal("␣ mark  q/Esc close", hints.text(h))
    assert.are.equal("␣ mark  q/Esc close", (hints.line(h)))
  end)

  it("hints.table and legend.help show caller-written key cells as written", function()
    local lines = hints.table { rows = { { "Enter (<CR>)", "open" } } }
    assert.is_truthy(lines[1]:find("Enter (<CR>)", 1, true))
    local hl = legend.help { { "Keys", { { "/ Enter, ? Enter", "next" } } } }
    assert.is_truthy(hl[2]:find("/ Enter, ? Enter", 1, true))
  end)
end)

describe("legend.rows", function()
  it("lays out the list-menu footer with a bullet and spans", function()
    local lines, spans, width = legend.rows {
      { key = "j/k", desc = "move" },
      { key = "<C-q>", desc = "never ask again" },
    }
    assert.are.equal(5, width)
    assert.are.same({ "  • j/k    move", "  • <C-q>  never ask again" }, lines)
    assert.are.same({ row = 0, col_start = 2, col_end = 5, hl = "PopupBullet" }, spans[1])
    assert.are.same({ row = 0, col_start = 6, col_end = 9, hl = "PopupKey" }, spans[2])
    assert.are.same({ row = 0, col_start = 13, col_end = 17, hl = "PopupKeyDesc" }, spans[3])
  end)

  it("pads by display width, so wide glyphs still align", function()
    local lines = legend.rows(
      { { key = "⏎", desc = "a" }, { key = "ab", desc = "b" } },
      { bullet = false, indent = 0 }
    )
    assert.are.same({ "⏎   a", "ab  b" }, lines)
  end)
end)

describe("legend.help", function()
  it("builds titled sections with one key column", function()
    local lines, spans = legend.help {
      { "Move", { { "j k", "down / up" } } },
      { "Quit", { { "q", "close" } } },
    }
    assert.are.same({ " Move", "   j k   down / up", "", " Quit", "   q     close" }, lines)
    assert.are.same({ row = 0, col_start = 1, col_end = 5, hl = "PopupGroup" }, spans[1])
    assert.are.same({ row = 1, col_start = 3, col_end = 6, hl = "PopupKey" }, spans[2])
  end)
end)

describe("hints", function()
  it("turns hints into a line whose spans tile it", function()
    local line, spans = hints.line { { "o", "browser" }, { "y", "url" } }
    assert.are.equal("o browser  y url", line)
    assert.are.same({
      { col_start = 0, col_end = 1, hl = "PopupKey" },
      { col_start = 1, col_end = 11, hl = "PopupKeyDesc" },
      { col_start = 11, col_end = 12, hl = "PopupKey" },
      { col_start = 12, col_end = 16, hl = "PopupKeyDesc" },
    }, spans)
  end)

  it("uses the caller's groups", function()
    local _, spans = hints.line({ { "o", "x" } }, { key_hl = "K", action_hl = "A" })
    assert.are.equal("K", spans[1].hl)
    assert.are.equal("A", spans[2].hl)
  end)

  it("drops trailing hints from a narrow footer but keeps `keep` ones", function()
    local chunks = hints.chunks({ { "a", "one" }, { "b", "two" }, { "?", "help", keep = true } }, 14)
    local text = ""
    for _, c in ipairs(chunks) do
      text = text .. c[1]
    end
    assert.is_truthy(text:find("? help", 1, true))
    assert.is_nil(text:find("b two", 1, true))
  end)

  it("wraps by words", function()
    assert.are.same({ "aaa bbb", "ccc" }, hints.wrap("aaa bbb ccc", 8))
  end)

  it("aligns a table and wraps under the action column", function()
    local lines = hints.table({ rows = { { "j", "down" }, { "gg", "first" } } }, { indent = 1, gap = 2 })
    assert.are.same({ " j   down", " gg  first" }, lines)
  end)
end)

describe("legend separator and key names", function()
  local function join(chunks)
    local t = ""
    for _, c in ipairs(chunks) do
      t = t .. c[1]
    end
    return t
  end

  it("hints.chunks takes opts.sep, used for the fit as well", function()
    local h = { { "a", "one" }, { "b", "two" }, { "q", "quit", keep = true } }
    assert.are.equal(" a one | b two | q quit ", join(hints.chunks(h, 80, { sep = " | " })))
    assert.are.equal(" a one  b two  q quit ", join(hints.chunks(h, 80)))
    -- " a one | b two | q quit " is 24 cells: with a 3-cell sep it needs 24, with the default 22
    assert.are.equal(" a one | q quit ", join(hints.chunks(h, 23, { sep = " | " })))
    assert.are.equal(" a one  b two  q quit ", join(hints.chunks(h, 23)))
  end)

  it("hints.SEP is untouched by opts.sep", function()
    hints.chunks({ { "a", "one" }, { "b", "two" } }, 80, { sep = "|" })
    assert.are.equal("  ", hints.SEP)
  end)

  it("legend.footer takes sep and reports the width it needs", function()
    local chunks, width = legend.footer({ { "a", "one" }, { "b", "two" } }, { sep = " | " })
    assert.are.equal(" a one | b two ", join(chunks))
    assert.are.equal(vim.fn.strdisplaywidth " a one | b two ", width)
  end)

  it("keys.plain writes the names of the icons, and label turns them back", function()
    local keys = require "popup.keys"
    assert.are.equal("Enter", keys.plain "⏎")
    assert.are.equal("S-Enter", keys.plain "⇧⏎")
    assert.are.equal("Space/Tab", keys.plain "␣/⇥")
    assert.are.equal("q/Esc", keys.plain "q/<Esc>")
    assert.are.equal("Enter", keys.plain "<CR>")
    assert.are.equal("<C-q>", keys.plain "<C-q>")
    assert.are.equal("j/k/Up/Down", keys.plain "j/k/↑/↓")
    assert.are.equal(keys.plain "⏎", keys.plain(keys.plain "⏎"))
  end)
end)
