--- Spec validation helpers shared by every popup.ui component: errors name the field path
--- (`choices[2].key: ...`) and are raised before anything opens.
local M = {}

function M.typename(v)
  if v == nil then
    return "nil"
  end
  return type(v)
end

function M.fail(path, msg)
  error(("%s: %s"):format(path, msg), 0)
end

local fail, typename = M.fail, M.typename

function M.expect_string(v, path, opts)
  if type(v) ~= "string" or (not (opts and opts.empty) and v == "") then
    fail(path, ("expected %sstring, got %s"):format(opts and opts.empty and "" or "non-empty ", typename(v)))
  end
  return v
end

function M.optional_string(v, path)
  if v ~= nil then
    return M.expect_string(v, path, { empty = true })
  end
end

function M.optional_bool(v, path)
  if v ~= nil and type(v) ~= "boolean" then
    fail(path, "expected boolean, got " .. typename(v))
  end
  return v
end

function M.reject_unknown(t, allowed, path)
  for k in pairs(t) do
    if not allowed[k] then
      fail(path .. "." .. tostring(k), "unknown field")
    end
  end
end

function M.expect_list(v, path)
  if type(v) ~= "table" or (next(v) ~= nil and not vim.islist(v)) then
    fail(path, "expected a list, got " .. typename(v))
  end
  return v
end

function M.callback(v, path)
  if v ~= nil and type(v) ~= "function" then
    fail(path, "expected function, got " .. typename(v))
  end
  return v
end

return M
