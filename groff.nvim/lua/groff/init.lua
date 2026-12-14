local config = require("groff.config")
local compiler = require("groff.compiler")
local templates = require("groff.templates")

local M = {}

local augroup_name = "GroffNvim"

---@param bufnr integer
local function setup_buffer_keymaps(bufnr)
  local map = function(lhs, rhs, desc)
    vim.keymap.set("n", lhs, rhs, { buffer = bufnr, silent = true, desc = desc })
  end

  map("<localleader>c", function()
    compiler.compile(bufnr)
  end, "Groff: Compile PDF")

  map("<localleader>v", function()
    compiler.view(bufnr)
  end, "Groff: View PDF")

  map("<localleader>it", function()
    templates.insert("tbl")
  end, "Groff: Insert tbl table")

  map("<localleader>ie", function()
    templates.insert("eqn")
  end, "Groff: Insert eqn equation")

  map("<localleader>ip", function()
    templates.insert("pic")
  end, "Groff: Insert pic diagram")

  map("<localleader>id", function()
    local macro = vim.b[bufnr].groff_macro or "ms"
    templates.insert(macro)
  end, "Groff: Insert document header")
end

---@param bufnr integer
---@param group integer
local function attach_buffer(bufnr, group)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end

  if not vim.b[bufnr].groff_macro then
    local ext = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":e")
    if ext ~= "" and config.options.packages[ext] then
      vim.b[bufnr].groff_macro = ext
    end
  end

  setup_buffer_keymaps(bufnr)

  vim.api.nvim_clear_autocmds({ group = group, event = "BufWritePost", buffer = bufnr })
  if config.options.compile_on_save then
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = group,
      buffer = bufnr,
      callback = function()
        compiler.compile(bufnr)
      end,
    })
  end
end

---@param opts? table
function M.setup(opts)
  config.setup(opts)

  local group = vim.api.nvim_create_augroup(augroup_name, { clear = true })

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "groff",
    callback = function(ev)
      attach_buffer(ev.buf, group)
    end,
  })

  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].filetype == "groff" then
      attach_buffer(bufnr, group)
    end
  end

  vim.api.nvim_create_user_command("GroffCompile", function()
    compiler.compile()
  end, { desc = "Compile current groff document to PDF" })

  vim.api.nvim_create_user_command("GroffView", function()
    compiler.view(0)
  end, { desc = "Open compiled PDF in configured viewer" })

  vim.api.nvim_create_user_command("GroffInsert", function(cmd_opts)
    templates.insert(cmd_opts.args)
  end, {
    nargs = 1,
    complete = function()
      return templates.available()
    end,
    desc = "Insert groff template or preprocessor block",
  })
end

return M
