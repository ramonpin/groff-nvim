local M = {}

M.namespace = vim.api.nvim_create_namespace("groff_diagnostics")

local severity_map = {
  error = vim.diagnostic.severity.ERROR,
  ["fatal error"] = vim.diagnostic.severity.ERROR,
  warning = vim.diagnostic.severity.WARN,
}

---@param file string
---@param buf_full string
---@param buf_tail string
---@return boolean
local function matches_buffer(file, buf_full, buf_tail)
  if file:sub(1, 1) == "/" or file:match("^%a:[/\\]") then
    return vim.fs.normalize(file) == buf_full
  end
  return vim.fn.fnamemodify(file, ":t") == buf_tail
end

---@param bufnr integer
---@param stderr? string
---@return vim.Diagnostic[]
function M.parse(bufnr, stderr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not stderr or stderr == "" then
    return {}
  end

  local raw_name = vim.api.nvim_buf_get_name(bufnr)
  if raw_name == "" then
    return {}
  end

  local buf_full = vim.fs.normalize(vim.fn.fnamemodify(raw_name, ":p"))
  local buf_tail = vim.fn.fnamemodify(buf_full, ":t")

  local diagnostics = {}
  local seen = {}

  for line in stderr:gmatch("[^\r\n]+") do
    local tool, file, lnum, sev, msg

    -- Format 1: <tool>:<file>:<lnum>: <sev>: <msg>
    local t1, f1, l1, s1, m1 = line:match("^([^:]+):([^:]+):(%d+):%s*(%a[%a%s]*):%s*(.+)$")
    if t1 and severity_map[s1:lower()] then
      tool, file, lnum, sev, msg = t1, f1, l1, s1, m1
    else
      -- Format 2: <tool>:<file>:<lnum>: <msg>
      local t2, f2, l2, m2 = line:match("^([^:]+):([^:]+):(%d+):%s*(.+)$")
      if t2 then
        tool, file, lnum, sev, msg = t2, f2, l2, "error", m2
      else
        -- Format 3 (legacy): <file>:<lnum>: <sev>: <msg>
        local f3, l3, s3, m3 = line:match("^([^:]+):(%d+):%s*(%a[%a%s]*):%s*(.+)$")
        if f3 then
          file, lnum, msg = f3, l3, m3
          if severity_map[s3:lower()] then
            sev = s3
          else
            sev = "warning"
            msg = s3 .. ": " .. m3
          end
        end
      end
    end

    if file and lnum and msg and matches_buffer(file, buf_full, buf_tail) then
      local row = math.max(0, tonumber(lnum) - 1)
      local severity = severity_map[(sev or "warning"):lower()] or vim.diagnostic.severity.WARN
      local formatted_msg = msg
      if tool and tool ~= "troff" and tool ~= "groff" then
        formatted_msg = string.format("[%s] %s", tool, msg)
      end

      local dedup_key = string.format("%d:%d:%s", row, severity, formatted_msg)
      if not seen[dedup_key] then
        seen[dedup_key] = true
        table.insert(diagnostics, {
          bufnr = bufnr,
          lnum = row,
          end_lnum = row,
          col = 0,
          severity = severity,
          source = "groff",
          message = formatted_msg,
        })
      end
    end
  end

  return diagnostics
end

---@param bufnr integer
---@param stderr? string
function M.parse_and_set(bufnr, stderr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  vim.diagnostic.set(M.namespace, bufnr, M.parse(bufnr, stderr), {})
end

---@param bufnr integer
function M.clear(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  vim.diagnostic.reset(M.namespace, bufnr)
end

return M
