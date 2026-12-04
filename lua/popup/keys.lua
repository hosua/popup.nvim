--- Key spelling for legends (design 07-ui-guidelines "Keys"): icons, never
--- angle-bracket names. `<CR>` -> `⏎`, `<Space>` -> `␣`, `<Tab>` -> `⇥`,
--- `<BS>` -> `⌫`, `<S-CR>` -> `⇧⏎`, `<S-Down>` -> `⇧↓`, `<Esc>` -> `Esc`.
--- Other keys stay as text (`j/k`, `<C-x>`, `<A-x>`, `<leader>gd`). Pure and
--- idempotent: an already-spelled key comes back unchanged.
local M = {}

local NAMED = {
  cr = "⏎",
  enter = "⏎",
  return_ = "⏎",
  ["return"] = "⏎",
  space = "␣",
  tab = "⇥",
  bs = "⌫",
  backspace = "⌫",
  esc = "Esc",
  up = "↑",
  down = "↓",
  left = "←",
  right = "→",
}

local function one(key)
  local bare = key:match "^<(.+)>$"
  if not bare then
    return key
  end
  local shift = bare:match "^[Ss]%-(.+)$"
  if shift then
    local base = NAMED[shift:lower()]
    return base and ("⇧" .. base) or key
  end
  return NAMED[bare:lower()] or key
end

--- @param key string
--- @return string
function M.label(key)
  if type(key) ~= "string" or key == "" or key == "/" then
    return key
  end
  if not key:find("/", 1, true) then
    return one(key)
  end
  -- "q/<Esc>" is a list of keys; split on "/" (a lone "/" part stays "/").
  local out, i = {}, 1
  while i <= #key do
    local j = key:find("/", i, true)
    local part = key:sub(i, (j or #key + 1) - 1)
    if part == "" and j then
      out[#out + 1] = "/"
      i = j + 2
    else
      out[#out + 1] = one(part)
      i = (j or #key) + 1
    end
  end
  return table.concat(out, "/")
end

return M
