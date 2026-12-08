-- popup.ui.confirm with real keys in real floats: answers, callbacks and their order, replacement by id.
local ui = require "popup.ui"
local float = require "popup.float"

local function feed(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "x", false)
end

local function open(extra)
  local log = { events = {} }
  local h = ui.confirm(vim.tbl_extend("force", {
    id = "spec.confirm",
    title = "Discard",
    lines = { "Lose changes?" },
    choices = { { key = "y", label = "discard" }, { key = "n", label = "keep", default = true } },
    on_choice = function(k)
      log.answer = k or "nil"
      log.events[#log.events + 1] = "choice:" .. (k or "nil")
    end,
    on_close = function(r)
      log.reason = r
      log.events[#log.events + 1] = "close:" .. r
    end,
  }, extra or {}))
  return h, log
end

describe("popup.ui.confirm", function()
  after_each(function()
    for _, h in pairs(vim.deepcopy(ui.open_lists)) do
      pcall(function()
        ui.open_lists[h.norm.id]:close()
      end)
    end
    vim.cmd "only"
  end)

  it("answers with the key, then closes with reason select", function()
    local h, log = open()
    assert.is_true(h:is_open())
    feed "y"
    assert.equals("y", log.answer)
    assert.same({ "choice:y", "close:select" }, log.events)
    assert.is_false(h:is_open())
    assert.is_nil(ui.open_lists["spec.confirm"])
  end)

  it("answers the selected row on <CR>: the default, then another after k", function()
    local _, log = open()
    feed "<CR>"
    assert.equals("n", log.answer)
    local _, log2 = open()
    feed "k<CR>"
    assert.equals("y", log2.answer)
  end)

  it("cancels on <Esc> and q with on_choice(nil) before on_close('quit')", function()
    local _, log = open()
    feed "<Esc>"
    assert.same({ "choice:nil", "close:quit" }, log.events)
    local _, log2 = open()
    feed "q"
    assert.equals("nil", log2.answer)
  end)

  it("ignores every other key (the window is not an editor)", function()
    local h, log = open()
    feed "ixd:<Left>"
    assert.is_true(h:is_open())
    assert.is_nil(log.answer)
    assert.is_false(vim.bo[vim.api.nvim_win_get_buf(h.ctl.win)].modifiable)
  end)

  it("replaces a window with the same id and another spec, refocuses an identical one", function()
    local h1, log1 = open()
    local h2 = open { title = "Other" }
    assert.is_false(h1:is_open())
    assert.equals("replaced", log1.reason)
    assert.equals("nil", log1.answer)
    local h3 = open { title = "Other" }
    assert.equals(h2, h3)
  end)

  it("returns the cursor to the window it came from", function()
    local origin = vim.api.nvim_get_current_win()
    open()
    assert.are_not.equals(origin, vim.api.nvim_get_current_win())
    feed "y"
    assert.equals(origin, vim.api.nvim_get_current_win())
  end)

  it("confirm.sync answers the default without a UI", function()
    local real = ui.has_ui
    ui.has_ui = function()
      return false
    end
    assert.equals(
      "n",
      ui.confirm.sync {
        title = "t",
        choices = { { key = "y", label = "y" }, { key = "n", label = "n", default = true } },
      }
    )
    ui.has_ui = real
  end)

  it("names the missing work package for a kind that is not ported yet", function()
    local ok, err = pcall(ui.list, { title = "x" })
    assert.is_false(ok)
    assert.matches("popup.ui.list is not implemented yet", err)
  end)

  it("raises with the field path before opening anything", function()
    local n = #vim.api.nvim_list_wins()
    local ok, err = pcall(ui.confirm, { choices = { { key = "y" } } })
    assert.is_false(ok)
    assert.matches("choices%[1%]%.label", err)
    assert.equals(n, #vim.api.nvim_list_wins())
    assert.is_false(float.is_open(nil))
  end)
end)
