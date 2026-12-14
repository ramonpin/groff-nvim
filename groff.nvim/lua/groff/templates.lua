local config = require("groff.config")

local M = {}

M.defaults = {
  ms = {
    ".TL",
    "Document Title",
    ".AU",
    "Author Name",
    ".AI",
    "Institution / Organization",
    ".AB",
    "Abstract text goes here.",
    ".AE",
    ".NH 1",
    "Introduction",
    ".LP",
    "First paragraph content.",
  },
  mom = {
    '.TITLE "Document Title"',
    '.AUTHOR "Author Name"',
    ".DOCTYPE DEFAULT",
    ".PRINTSTYLE TYPESET",
    ".PAPER A4",
    ".START",
    '.HEADING 1 "Introduction"',
    ".PP",
    "First paragraph content.",
  },
  tbl = {
    ".TS",
    "allbox tab(|);",
    "cb cb cb",
    "l c r.",
    "Header 1|Header 2|Header 3",
    "Left|Center|100",
    ".TE",
  },
  eqn = {
    ".EQ",
    "delim $$",
    "int from 0 to inf e sup { - x sup 2 } dx = { sqrt pi } over 2",
    ".EN",
  },
  pic = {
    ".PS",
    'box "Input" wid 1.2 ht 0.6',
    "arrow right 0.8",
    'box "Process" wid 1.2 ht 0.6',
    "arrow right 0.8",
    'box "Output" wid 1.2 ht 0.6',
    ".PE",
  },
}

---@param kind string
---@return string[]?
function M.get(kind)
  local custom = config.options.templates and config.options.templates[kind]
  if custom ~= nil then
    return custom
  end
  return M.defaults[kind]
end

---@return string[]
function M.available()
  local seen = {}
  local keys = {}

  for k in pairs(M.defaults) do
    seen[k] = true
    table.insert(keys, k)
  end

  if config.options.templates then
    for k in pairs(config.options.templates) do
      if not seen[k] then
        seen[k] = true
        table.insert(keys, k)
      end
    end
  end

  table.sort(keys)
  return keys
end

---@param kind string
---@return boolean
function M.insert(kind)
  local lines = M.get(kind)
  if not lines then
    vim.notify("Unknown template: " .. tostring(kind), vim.log.levels.WARN, { title = "groff.nvim" })
    return false
  end

  local row = vim.api.nvim_win_get_cursor(0)[1]
  local current_line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1] or ""

  if current_line:match("^%s*$") then
    vim.api.nvim_buf_set_lines(0, row - 1, row, false, lines)
    vim.api.nvim_win_set_cursor(0, { row, 0 })
  else
    vim.api.nvim_buf_set_lines(0, row, row, false, lines)
    vim.api.nvim_win_set_cursor(0, { row + 1, 0 })
  end

  return true
end

function M.select()
  vim.ui.select(M.available(), { prompt = "Insert groff template:" }, function(choice)
    if choice then
      M.insert(choice)
    end
  end)
end

return M
