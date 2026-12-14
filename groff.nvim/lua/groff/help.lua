local compiler = require("groff.compiler")
local config = require("groff.config")
local macros = require("groff.macros")

local M = {}

---@return string
function M.extract_word_under_cursor()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1 -- 1-indexed

  if line == "" then
    return ""
  end

  if line:sub(1, 1) == "." then
    local macro_end = line:find("%s", 2) or (#line + 1)
    if col <= macro_end then
      return line:sub(1, macro_end - 1)
    end
  end

  local left = col
  while left > 1 and line:sub(left - 1, left - 1):match("[%w_%.%-]") do
    left = left - 1
  end

  local right = col
  while right <= #line and line:sub(right, right):match("[%w_%-]") do
    right = right + 1
  end

  local token = line:sub(left, right - 1)
  if token ~= "" then
    return token
  end

  return vim.fn.expand("<cword>")
end

---@param word? string
---@return boolean, table?
function M.hover_doc(word)
  local target = (word and word ~= "") and word or M.extract_word_under_cursor()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local entry = macros.lookup(target, 0, row)

  if not entry then
    vim.notify(
      "No documentation found for '" .. tostring(target) .. "'. Use :GroffHelp or :help groff",
      vim.log.levels.WARN,
      { title = "groff.nvim" }
    )
    return false, nil
  end

  local lines = {
    string.format("### `%s` `[%s]`", entry.name, entry.category),
    "",
    "```groff",
  }
  for usage_line in entry.usage:gmatch("[^\n]+") do
    table.insert(lines, usage_line)
  end
  table.insert(lines, "```")
  table.insert(lines, "")
  table.insert(lines, entry.doc)

  vim.lsp.util.open_floating_preview(lines, "markdown", {
    border = "rounded",
    focus_id = "groff_doc",
  })

  return true, entry
end

---@param bufnr? integer
---@return integer, integer
function M.show_help(bufnr)
  bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr

  local macro = vim.b[bufnr].groff_macro or "ms"
  local flags = compiler.detect_filter_flags(bufnr)
  local flags_str = #flags > 0 and table.concat(flags, " ") or "ninguno"
  local pdf_path = compiler.get_pdf_path(bufnr)
  if pdf_path == "" then
    pdf_path = "(buffer sin guardar)"
  end

  local localleader = vim.g.maplocalleader
  if localleader == nil or localleader == "" then
    localleader = "\\"
  end

  local lines = {
    "# groff.nvim — Ayuda Rápida",
    "",
    "## Estado del Buffer",
    string.format("- **Macro-paquete:** `%s`", macro),
    string.format("- **Filtros detectados:** `%s`", flags_str),
    string.format("- **PDF destino:** `%s`", pdf_path),
    string.format("- **Visor / Compilar al guardar:** `%s` / `%s`", config.options.viewer, tostring(config.options.compile_on_save)),
    "",
    "## Atajos (`<localleader>` = `" .. localleader .. "`)",
    "- `<localleader>c`   Compilar a PDF (`:GroffCompile`)",
    "- `<localleader>v`   Ver PDF en visor (`:GroffView`)",
    "- `<localleader>it`  Insertar plantilla `tbl` (`.TS` / `.TE`)",
    "- `<localleader>ie`  Insertar plantilla `eqn` (`.EQ` / `.EN`)",
    "- `<localleader>ip`  Insertar plantilla `pic` (`.PS` / `.PE`)",
    "- `<localleader>id`  Insertar cabecera del documento (`ms` o `mom`)",
    "- `<localleader>is`  Selector interactivo de plantillas",
    "- `<localleader>?`   Mostrar esta ayuda",
    "- `K`                Documentación de la macro bajo el cursor (`:GroffDoc`)",
    "- `<C-x><C-o>`       Autocompletado contextual de macros (`omnifunc`)",
    "",
    "## Comandos y Manual",
    "- `:GroffCompile`  `:GroffView`  `:GroffInsert [plantilla]`",
    "- `:GroffDoc [macro]`  `:GroffHelp`  `:help groff`",
    "",
    "_Pulsa `q` o `<Esc>` para cerrar esta ventana._",
  }

  local scratch = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(scratch, 0, -1, false, lines)
  vim.bo[scratch].modifiable = false
  vim.bo[scratch].bufhidden = "wipe"
  vim.bo[scratch].filetype = "markdown"

  local width = math.min(76, math.max(50, vim.o.columns - 6))
  local height = math.min(#lines, math.max(12, vim.o.lines - 6))
  local row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1)
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))

  local win = vim.api.nvim_open_win(scratch, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " groff.nvim ",
    title_pos = "center",
  })

  local close = function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  vim.keymap.set("n", "q", close, { buffer = scratch, silent = true, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = scratch, silent = true, nowait = true })

  return win, scratch
end

return M
