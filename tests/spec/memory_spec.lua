-- What popup.nvim keeps after a window is gone: no text copies in the registry, no autocommands of a
-- finished toast, and a (debounced) request to give the freed C heap back.
local popup = require "popup"
local create = require "popup.create"
local float = require "popup.float"
local heap = require "popup.heap"

local function registry()
  for i = 1, 20 do
    local name, value = debug.getupvalue(create.getoptions, i)
    if name == "registry" then
      return value
    end
  end
  error "popup.create has no `registry` upvalue"
end

local TOAST_EVENTS = { "CursorMoved", "InsertEnter", "BufLeave", "WinScrolled" }

local function toast_autocmds()
  local groups, n = {}, 0
  for _, a in ipairs(vim.api.nvim_get_autocmds { event = TOAST_EVENTS }) do
    if a.group_name and a.group_name:find "^popup_toast_" and not groups[a.group_name] then
      groups[a.group_name], n = true, n + 1
    end
  end
  return n
end

describe("popup registry", function()
  after_each(function()
    popup.clear()
  end)

  it("keeps no copy of the text while a popup is open", function()
    local win = popup.create({ "alpha", "beta" }, { padding = { 0, 1, 0, 1 }, maxwidth = 3 })
    local st = registry()[win]
    assert.is_not_nil(st)
    assert.is_nil(st.lines)
    assert.is_nil(st.opts.lines)
    popup.move(win, { line = 4, minwidth = 10 })
    assert.is_nil(st.opts.lines)
    popup.settext(win, { "gamma" })
    assert.is_nil(st.opts.lines)
    assert.is_nil(st.lines)
    assert.is_nil(popup.getoptions(win).lines)
  end)

  it("still sizes a wrapped popup from its text", function()
    local win = popup.create({ ("x"):rep(30) }, { maxwidth = 10 })
    assert.are.equal(3, vim.api.nvim_win_get_config(win).height)
    popup.move(win, { maxwidth = 15 })
    assert.are.equal(2, vim.api.nvim_win_get_config(win).height)
  end)

  it("forgets a closed popup", function()
    local win = popup.create("x", {})
    popup.close(win)
    assert.is_nil(registry()[win])
  end)
end)

describe("toast autocommands", function()
  it("leaves none behind when it times out with the cursor at rest", function()
    local before = toast_autocmds()
    float.toast({ "hello" }, { timeout_ms = 30 })
    assert.are.equal(before + 1, toast_autocmds())
    vim.wait(500, function()
      return toast_autocmds() == before
    end, 10)
    assert.are.equal(before, toast_autocmds())
  end)

  it("leaves none behind when its window is closed from outside", function()
    local before = toast_autocmds()
    local win = float.toast({ "hello" }, { timeout_ms = 60000 })
    vim.api.nvim_win_close(win, true)
    assert.are.equal(before, toast_autocmds())
  end)

  it("still closes on the first cursor move", function()
    local win = float.toast({ "hello" }, { timeout_ms = 60000 })
    vim.api.nvim_exec_autocmds("CursorMoved", {})
    assert.is_false(vim.api.nvim_win_is_valid(win))
    assert.are.equal(0, toast_autocmds())
  end)
end)

describe("heap release after a window closes", function()
  local calls, saved

  before_each(function()
    calls = 0
    saved = package.loaded["opentui.heap"]
    package.loaded["opentui.heap"] = {
      release = function()
        calls = calls + 1
      end,
    }
  end)

  after_each(function()
    package.loaded["opentui.heap"] = saved
    popup.clear()
  end)

  it("asks once per closed popup", function()
    local a = popup.create("a", {})
    local b = popup.create("b", {})
    assert.are.equal(0, calls)
    popup.close(a)
    assert.are.equal(1, calls)
    popup.close(b)
    assert.are.equal(2, calls)
  end)

  it("asks for a float, a toast and a note too", function()
    local f = float.open { rect = { row = 0, col = 0, width = 5, height = 1 } }
    float.close(f)
    assert.are.equal(1, calls)
    local t = float.toast({ "x" }, { timeout_ms = 60000 })
    vim.api.nvim_win_close(t, true)
    assert.are.equal(2, calls)
    local _, n = float.note({ "x" }, { focus_id = "memory_spec" })
    vim.api.nvim_win_close(n, true)
    assert.are.equal(3, calls)
  end)

  it("does not ask for a window popup.nvim did not open", function()
    local buf = vim.api.nvim_create_buf(false, true)
    local win = vim.api.nvim_open_win(buf, false, { relative = "editor", row = 0, col = 0, width = 3, height = 1 })
    vim.api.nvim_win_close(win, true)
    assert.are.equal(0, calls)
  end)

  it("adds one autocommand in all, however many popups open", function()
    local n = #vim.api.nvim_get_autocmds { group = "PopupHeap" }
    for _ = 1, 20 do
      popup.close((popup.create("x", {})))
    end
    assert.are.equal(n, #vim.api.nvim_get_autocmds { group = "PopupHeap" })
    assert.are.equal(1, n)
  end)

  it("forgets the windows it tracked", function()
    popup.clear()
    local before = heap.tracked()
    for _ = 1, 10 do
      popup.close((popup.create("x", {})))
    end
    assert.are.equal(before, heap.tracked())
  end)

  it("does nothing, and does not fail, when opentui.nvim is not installed", function()
    package.loaded["opentui.heap"] = nil
    package.preload["opentui.heap"] = function()
      error "module 'opentui.heap' not found"
    end
    local ok = pcall(function()
      popup.close((popup.create("x", {})))
    end)
    package.preload["opentui.heap"] = nil
    assert.is_true(ok)
    assert.are.equal(0, calls)
  end)
end)
