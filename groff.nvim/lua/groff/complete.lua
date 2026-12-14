local macros = require("groff.macros")

local M = {}

---@param findstart integer
---@param base string
---@return integer|table[]
function M.omnifunc(findstart, base)
  if findstart == 1 then
    local line = vim.api.nvim_get_current_line()
    local col = vim.api.nvim_win_get_cursor(0)[2]
    local before = line:sub(1, col)

    if before:match("^%.[%w_%-]*$") then
      return 0
    end

    local start = before:match("()[%w_%.%-]*$")
    return (start or (col + 1)) - 1
  end

  local row = vim.api.nvim_win_get_cursor(0)[1]
  local ctx = macros.detect_context(0, row)
  local items = macros.for_context(ctx)
  local prefix = (base or ""):lower()

  local matches = {}
  for _, item in ipairs(items) do
    if prefix == "" or item.name:lower():sub(1, #prefix) == prefix then
      table.insert(matches, {
        word = item.name,
        abbr = item.name,
        menu = "[" .. item.category .. "]",
        info = item.usage .. "\n\n" .. item.doc,
        kind = item.name:sub(1, 1) == "." and "M" or "K",
      })
    end
  end

  return matches
end

return M
