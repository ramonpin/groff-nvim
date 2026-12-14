local config = require("groff.config")

local M = {}

local active_pids = {}
M._active_pids = active_pids

---@param pid? integer
---@return boolean
local function is_alive(pid)
  return pid ~= nil and vim.uv.kill(pid, 0) == 0
end

---@param pdf_path string
---@return string
local function normalize_path(pdf_path)
  return vim.fs.normalize(vim.fn.fnamemodify(pdf_path, ":p"))
end

function M.reset()
  for k in pairs(active_pids) do
    active_pids[k] = nil
  end
end

---@param pdf_path string
---@return boolean
function M.open(pdf_path)
  if not pdf_path or pdf_path == "" or vim.fn.filereadable(pdf_path) == 0 then
    vim.notify("PDF not found: " .. tostring(pdf_path), vim.log.levels.WARN, { title = "groff.nvim" })
    return false
  end

  local norm_path = normalize_path(pdf_path)
  local viewer = config.options.viewer

  if viewer == "sioyek" then
    if vim.fn.executable("sioyek") == 0 then
      vim.notify("Viewer not found in PATH: sioyek", vim.log.levels.ERROR, { title = "groff.nvim" })
      return false
    end
    vim.system({ "sioyek", "--reuse-window", norm_path }, { detach = true })
    return true
  end

  if viewer == "mupdf" then
    if vim.fn.executable("mupdf") == 0 then
      vim.notify("Viewer not found in PATH: mupdf", vim.log.levels.ERROR, { title = "groff.nvim" })
      return false
    end

    local existing_pid = active_pids[norm_path]
    if is_alive(existing_pid) then
      vim.uv.kill(existing_pid, "sighup")
      return true
    end
    active_pids[norm_path] = nil

    local proc = vim.system({ "mupdf", norm_path }, { detach = true }, function()
      active_pids[norm_path] = nil
    end)
    active_pids[norm_path] = proc.pid
    return true
  end

  vim.notify("Unsupported PDF viewer: " .. tostring(viewer), vim.log.levels.ERROR, { title = "groff.nvim" })
  return false
end

---@param pdf_path string
function M.refresh(pdf_path)
  if not pdf_path or pdf_path == "" then
    return
  end

  if config.options.viewer == "mupdf" then
    local norm_path = normalize_path(pdf_path)
    local existing_pid = active_pids[norm_path]
    if is_alive(existing_pid) then
      vim.uv.kill(existing_pid, "sighup")
    else
      active_pids[norm_path] = nil
    end
  end
end

return M
