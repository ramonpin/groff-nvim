local config = require("groff.config")
local diagnostics = require("groff.diagnostics")
local viewer = require("groff.viewer")

local M = {}

local compile_seq = {}

---@param pdf_path string
---@param data string
---@return boolean, string?
local function write_pdf_atomic(pdf_path, data)
  local tmp_path = string.format("%s.tmp.%d.%s", pdf_path, vim.fn.getpid(), tostring(vim.uv.hrtime()))
  local fd, open_err = io.open(tmp_path, "wb")
  if not fd then
    return false, tostring(open_err)
  end

  local ok_write, write_err = fd:write(data)
  local ok_close, close_err = fd:close()
  if not ok_write or not ok_close then
    os.remove(tmp_path)
    return false, tostring(write_err or close_err)
  end

  local ok_rename, rename_err = vim.uv.fs_rename(tmp_path, pdf_path)
  if not ok_rename then
    os.remove(tmp_path)
    return false, tostring(rename_err)
  end

  return true, nil
end

---@param bufnr integer
---@return string[]
function M.detect_filter_flags(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local detected = {}
  local flags_set = {}
  local flags = {}

  for _, line in ipairs(lines) do
    for name, filter in pairs(config.options.filters) do
      if not detected[name] and filter.start_pattern and line:match(filter.start_pattern) then
        detected[name] = true
        if filter.flag and not flags_set[filter.flag] then
          flags_set[filter.flag] = true
          table.insert(flags, filter.flag)
        end
      end
    end
  end

  table.sort(flags)
  return flags
end

---@param bufnr? integer
---@return string
function M.get_pdf_path(bufnr)
  bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  local src_path = vim.api.nvim_buf_get_name(bufnr)
  if src_path == "" then
    return ""
  end
  return vim.fs.normalize(vim.fn.fnamemodify(src_path, ":p:r") .. ".pdf")
end

---@param bufnr? integer
---@return string[]?, table?, string?
function M.build_command(bufnr)
  bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  local src_path = vim.api.nvim_buf_get_name(bufnr)
  if src_path == "" then
    return nil, nil, "Save the buffer before compiling."
  end

  local macro = vim.b[bufnr].groff_macro or vim.fn.fnamemodify(src_path, ":e")
  local pkg = config.options.packages[macro]
  if not pkg then
    return nil, nil, "Unknown groff macro package: " .. tostring(macro)
  end

  local cmd = { pkg.cmd }
  vim.list_extend(cmd, pkg.args or {})

  if config.options.encoding and config.options.encoding ~= "" then
    table.insert(cmd, "-K" .. config.options.encoding)
  end

  if config.options.warnings then
    local warn_args = pkg.warning_args
    if warn_args == nil then
      warn_args = { "-ww" }
    end
    vim.list_extend(cmd, warn_args)
  end

  vim.list_extend(cmd, M.detect_filter_flags(bufnr))
  table.insert(cmd, src_path)

  return cmd, pkg, nil
end

---@param bufnr? integer
---@param opts? { open_viewer?: boolean, on_done?: fun(ok: boolean, res?: vim.SystemCompleted) }
function M.compile(bufnr, opts)
  bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  opts = opts or {}

  local cmd, pkg, err = M.build_command(bufnr)
  if not cmd or not pkg then
    vim.notify(err or "Failed to build groff command", vim.log.levels.WARN, { title = "groff.nvim" })
    if opts.on_done then
      opts.on_done(false)
    end
    return
  end

  if vim.fn.executable(pkg.cmd) == 0 then
    vim.notify("Compiler not found in PATH: " .. tostring(pkg.cmd), vim.log.levels.ERROR, { title = "groff.nvim" })
    if opts.on_done then
      opts.on_done(false)
    end
    return
  end

  local src_path = vim.api.nvim_buf_get_name(bufnr)
  local pdf_path = M.get_pdf_path(bufnr)
  local src_dir = vim.fn.fnamemodify(src_path, ":p:h")
  local macro = vim.b[bufnr].groff_macro or vim.fn.fnamemodify(src_path, ":e")
  local flags = M.detect_filter_flags(bufnr)

  local seq = (compile_seq[bufnr] or 0) + 1
  compile_seq[bufnr] = seq

  vim.system(cmd, { cwd = src_dir, text = false }, function(res)
    vim.schedule(function()
      if compile_seq[bufnr] ~= seq then
        if opts.on_done then
          opts.on_done(false, res)
        end
        return
      end

      diagnostics.parse_and_set(bufnr, res.stderr or "")

      if res.code ~= 0 then
        vim.notify("Compilation failed (exit " .. res.code .. ")", vim.log.levels.ERROR, { title = "groff.nvim" })
        if opts.on_done then
          opts.on_done(false, res)
        end
        return
      end

      if not res.stdout or #res.stdout == 0 then
        vim.notify("Compilation produced no PDF output", vim.log.levels.WARN, { title = "groff.nvim" })
        if opts.on_done then
          opts.on_done(false, res)
        end
        return
      end

      local ok_write, write_err = write_pdf_atomic(pdf_path, res.stdout)
      if not ok_write then
        vim.notify("Failed to write PDF: " .. tostring(write_err), vim.log.levels.ERROR, { title = "groff.nvim" })
        if opts.on_done then
          opts.on_done(false, res)
        end
        return
      end

      if opts.open_viewer then
        viewer.open(pdf_path)
      else
        viewer.refresh(pdf_path)
      end

      if config.options.notify_on_success then
        local pdf_name = vim.fn.fnamemodify(pdf_path, ":t")
        local suffix = #flags > 0 and (", " .. table.concat(flags, " ")) or ""
        vim.notify(
          string.format("Compiled %s (%s%s)", pdf_name, tostring(macro), suffix),
          vim.log.levels.INFO,
          { title = "groff.nvim" }
        )
      end

      if opts.on_done then
        opts.on_done(true, res)
      end
    end)
  end)
end

---@param bufnr? integer
function M.view(bufnr)
  bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  local pdf_path = M.get_pdf_path(bufnr)
  if pdf_path ~= "" and vim.fn.filereadable(pdf_path) == 1 then
    viewer.open(pdf_path)
  else
    M.compile(bufnr, { open_viewer = true })
  end
end

return M
