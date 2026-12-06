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

--- Rewrite every whole `<...>` token in place and leave all other text
--- (including every "/") untouched, so "q/<Esc>" -> "q/Esc" while prose such
--- as "/ Enter, ? Enter" or "a//b" comes back as written.
--- @param key string
--- @return string
function M.label(key)
  if type(key) ~= "string" or key == "" then
    return key
  end
  return (key:gsub("<[^<>]+>", one))
end

local NAMES = {
  { "⇧⏎", "S-Enter" },
  { "⇧⇥", "S-Tab" },
  { "⇧↓", "S-Down" },
  { "⇧↑", "S-Up" },
  { "⏎", "Enter" },
  { "␣", "Space" },
  { "⇥", "Tab" },
  { "⌫", "BS" },
  { "↑", "Up" },
  { "↓", "Down" },
  { "←", "Left" },
  { "→", "Right" },
}

--- The same key written with names, for a legend with icons off: `⏎` -> `Enter`,
--- `␣/⇥` -> `Space/Tab`, `<CR>` -> `Enter`, `q/<Esc>` -> `q/Esc`. Other keys come
--- back as they are. Pure and idempotent.
--- @param key string
--- @return string
function M.plain(key)
  if type(key) ~= "string" or key == "" then
    return key
  end
  local shown = M.label(key)
  for _, pair in ipairs(NAMES) do
    shown = shown:gsub(pair[1], pair[2])
  end
  return shown
end

return M
