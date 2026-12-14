plugin_dir := justfile_directory() / "groff.nvim"

_default:
    @just --list

# Ejecuta todas las comprobaciones (sintaxis Lua, formato Markdown y tests)
check: check-lua fmt-check test

# Ejecuta la suite headless de tests unitarios y de integración
test:
    nvim --headless -u NONE -l tests/run.lua

# Verifica sintaxis Lua de todos los archivos del plugin y tests con loadfile()
check-lua:
    #!/usr/bin/env bash
    set -euo pipefail
    nvim --headless -u NONE -l /dev/stdin <<'LUA'
    local files = vim.fn.globpath("groff.nvim,tests", "**/*.lua", false, true)
    table.sort(files)
    local ok_all = true
    for _, f in ipairs(files) do
      local fn, err = loadfile(f)
      if not fn then
        ok_all = false
        io.stderr:write("Syntax error in " .. f .. ": " .. tostring(err) .. "\n")
      end
    end
    if not ok_all then
      os.exit(1)
    end
    print("Checked " .. #files .. " Lua files: OK")
    LUA

# Formatea la documentación Markdown con deno fmt
fmt:
    deno fmt README.md gu_a_de_implementaci_n_y_arquitectura_de_groff_nvim.md

# Verifica el formato de la documentación Markdown sin modificar archivos
fmt-check:
    deno fmt --check README.md gu_a_de_implementaci_n_y_arquitectura_de_groff_nvim.md

# Comprueba dependencias del sistema necesarias para el plugin y desarrollo
check-deps:
    #!/usr/bin/env bash
    set -euo pipefail
    missing=0
    for cmd in nvim groff pdfmom tbl eqn pic deno; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf "OK   %-8s -> %s\n" "$cmd" "$(command -v "$cmd")"
        else
            printf "MISS %-8s\n" "$cmd"
            missing=1
        fi
    done
    has_viewer=0
    for viewer in sioyek mupdf; do
        if command -v "$viewer" >/dev/null 2>&1; then
            printf "OK   %-8s -> %s\n" "$viewer" "$(command -v "$viewer")"
            has_viewer=1
        else
            printf "OPT  %-8s -> not installed\n" "$viewer"
        fi
    done
    if [ "$has_viewer" -eq 0 ]; then
        echo "WARNING: neither sioyek nor mupdf found in PATH" >&2
    fi
    exit "$missing"

# Genera etiquetas de ayuda Vim (:help groff)
helptags:
    nvim --headless -u NONE -c "helptags {{plugin_dir}}/doc" -c "qa!"

# Abre Neovim con tu configuración habitual (LazyVim) cargando groff.nvim local
try file="":
    nvim \
        -c "lua local p = '{{plugin_dir}}'; vim.opt.rtp:prepend(p); vim.opt.rtp:append(p .. '/after'); dofile(p .. '/ftdetect/groff.lua'); require('groff').setup(); if vim.api.nvim_buf_get_name(0) ~= '' then vim.cmd('filetype detect') end" \
        {{ if file != "" { quote(file) } else { "" } }}

# Abre una sesión aislada (-u NONE) con groff.nvim, virtual_text y ayudas visibles
try-clean file="":
    nvim -u NONE \
        --cmd "set rtp^={{plugin_dir}} | set rtp+={{plugin_dir}}/after | filetype plugin indent on | syntax on" \
        -c "lua vim.diagnostic.config({ virtual_text = true, severity_sort = true }); vim.opt.completeopt = { 'menuone', 'noinsert', 'popup' }; vim.opt.statusline = '%f %m [%{&ft}:%{get(b:,\"groff_macro\",\"?\")}] %= %l:%c'; dofile('{{plugin_dir}}/ftdetect/groff.lua'); require('groff').setup(); vim.notify('groff.nvim listo | <localleader>=\\\\ | \\\\? ayuda | K doc | <C-x><C-o> completar', vim.log.levels.INFO, { title = 'groff.nvim' })" \
        {{ if file != "" { quote(file) } else { "" } }}
