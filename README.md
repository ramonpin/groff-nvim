# `groff.nvim`

Plugin de Neovim compatible con **LazyVim** para editar, validar y compilar
documentos `groff` (`ms` y `mom`) con detección automática de preprocesadores
(`tbl`, `eqn`, `pic`), diagnósticos nativos mediante `vim.diagnostic` y recarga
de visores (`sioyek` y `mupdf`).

## Estructura del Repositorio

```text
.
├── groff.nvim/                                        # Código del plugin (runtimepath de Neovim)
│   ├── after/syntax/groff.vim
│   ├── doc/groff.txt
│   ├── ftdetect/groff.lua
│   └── lua/groff/
├── examples/                                          # Ejemplos de la guía en ms y mom
│   ├── guia_groff_nvim.mom
│   └── guia_groff_nvim.ms
├── tests/
│   └── run.lua                                        # Suite headless de tests unitarios y de integración
├── justfile                                           # Tareas de desarrollo
├── README.md
└── gu_a_de_implementaci_n_y_arquitectura_de_groff_nvim.md
```

## Requisitos

- Neovim `>= 0.10` (probado en `0.12.2` con GNU `groff 1.23.0`)
- `groff` y `pdfmom` en `$PATH`
- Visor PDF: `sioyek` o `mupdf`

## Instalación en LazyVim

Crea `~/.config/nvim/lua/plugins/groff.lua`. El bloque `init` es necesario
porque Neovim asigna por defecto el filetype `xmath` a `.ms` y `ft = "groff"`
cargaría `ftdetect/groff.lua` demasiado tarde.

### Desde GitHub (recomendado)

Como el código del plugin reside en el subdirectorio `groff.nvim/`, `init` añade
tanto `groff.nvim/` como `groff.nvim/after` a `vim.opt.rtp` además de registrar
las extensiones `.ms` y `.mom`:

```lua
return {
  {
    "ramonpin/groff-nvim",
    name = "groff.nvim",
    ft = "groff",
    init = function(plugin)
      local rtp_dir = plugin.dir .. "/groff.nvim"
      vim.opt.rtp:append(rtp_dir)
      vim.opt.rtp:append(rtp_dir .. "/after")

      vim.filetype.add({
        extension = {
          ms = function(_, bufnr)
            vim.b[bufnr].groff_macro = "ms"
            return "groff"
          end,
          mom = function(_, bufnr)
            vim.b[bufnr].groff_macro = "mom"
            return "groff"
          end,
        },
      })
    end,
    opts = {
      viewer = "sioyek", -- "sioyek" | "mupdf"
      compile_on_save = true,
    },
    config = function(_, opts)
      require("groff").setup(opts)
    end,
    keys = {
      { "<localleader>c", desc = "Groff: Compile PDF", ft = "groff" },
      { "<localleader>v", desc = "Groff: View PDF", ft = "groff" },
      { "<localleader>it", desc = "Groff: Insert tbl table", ft = "groff" },
      { "<localleader>ie", desc = "Groff: Insert eqn equation", ft = "groff" },
      { "<localleader>ip", desc = "Groff: Insert pic diagram", ft = "groff" },
      { "<localleader>id", desc = "Groff: Insert document header", ft = "groff" },
      { "<localleader>is", desc = "Groff: Select template to insert", ft = "groff" },
      { "<localleader>?", desc = "Groff: Show help & status", ft = "groff" },
    },
  },
  {
    "folke/which-key.nvim",
    optional = true,
    opts = {
      spec = {
        { "<localleader>i", group = "insert (groff)", mode = "n" },
      },
    },
  },
}
```

### Desde una copia local (desarrollo)

Si trabajas sobre un clon local, apunta `dir` directamente al subdirectorio
`groff.nvim/` del repositorio:

```lua
return {
  {
    dir = "/ruta/al/repo/groff.nvim",
    name = "groff.nvim",
    ft = "groff",
    init = function()
      vim.filetype.add({
        extension = {
          ms = function(_, bufnr)
            vim.b[bufnr].groff_macro = "ms"
            return "groff"
          end,
          mom = function(_, bufnr)
            vim.b[bufnr].groff_macro = "mom"
            return "groff"
          end,
        },
      })
    end,
    opts = {
      viewer = "sioyek", -- "sioyek" | "mupdf"
      compile_on_save = true,
    },
    config = function(_, opts)
      require("groff").setup(opts)
    end,
    keys = {
      { "<localleader>c", desc = "Groff: Compile PDF", ft = "groff" },
      { "<localleader>v", desc = "Groff: View PDF", ft = "groff" },
      { "<localleader>it", desc = "Groff: Insert tbl table", ft = "groff" },
      { "<localleader>ie", desc = "Groff: Insert eqn equation", ft = "groff" },
      { "<localleader>ip", desc = "Groff: Insert pic diagram", ft = "groff" },
      { "<localleader>id", desc = "Groff: Insert document header", ft = "groff" },
      { "<localleader>is", desc = "Groff: Select template to insert", ft = "groff" },
      { "<localleader>?", desc = "Groff: Show help & status", ft = "groff" },
    },
  },
  {
    "folke/which-key.nvim",
    optional = true,
    opts = {
      spec = {
        { "<localleader>i", group = "insert (groff)", mode = "n" },
      },
    },
  },
}
```

## Opciones por defecto

```lua
require("groff").setup({
  viewer = "sioyek", -- "sioyek" | "mupdf"
  compile_on_save = true,
  notify_on_success = true,
  encoding = "utf8",
  warnings = true,
  filters = {
    tbl = { flag = "-t", start_pattern = "^%.TS%f[%s%z]", end_pattern = "^%.TE%f[%s%z]" },
    eqn = { flag = "-e", start_pattern = "^%.EQ%f[%s%z]", end_pattern = "^%.EN%f[%s%z]" },
    pic = { flag = "-p", start_pattern = "^%.PS%f[%s%z]", end_pattern = "^%.PE%f[%s%z]" },
  },
  packages = {
    ms = { cmd = "groff", args = { "-ms", "-Tpdf" }, warning_args = { "-ww" } },
    mom = { cmd = "pdfmom", args = {}, warning_args = { "-ww", "-Wreg", "-Wmac" } },
  },
  templates = {},
})
```

## Atajos y Comandos

Atajos locales al buffer (`filetype=groff`):

| Atajo             | Acción                                           |
| ----------------- | ------------------------------------------------ |
| `<localleader>c`  | Compila el buffer actual a `<nombre>.pdf`        |
| `<localleader>v`  | Abre el PDF (o compila y abre si aún no existe)  |
| `<localleader>it` | Inserta plantilla `tbl` (`.TS` / `.TE`)          |
| `<localleader>ie` | Inserta plantilla `eqn` (`.EQ` / `.EN`)          |
| `<localleader>ip` | Inserta plantilla `pic` (`.PS` / `.PE`)          |
| `<localleader>id` | Inserta cabecera de documento (`ms` o `mom`)     |
| `<localleader>is` | Abre selector interactivo de plantillas          |
| `<localleader>?`  | Abre ventana flotante de ayuda y estado          |
| `K`               | Documentación de la macro bajo el cursor         |
| `<C-x><C-o>`      | Autocompletado contextual de macros (`omnifunc`) |

Comandos y documentación:

- `:GroffCompile`
- `:GroffView`
- `:GroffInsert [ms|mom|tbl|eqn|pic|...]` (sin argumentos abre selector)
- `:GroffDoc [macro]`
- `:GroffHelp`
- `:help groff`

## Desarrollo

El repositorio incluye un [justfile](file:///dev/shm/groff-nvim/justfile) con
las recetas habituales:

| Comando                    | Descripción                                                               |
| -------------------------- | ------------------------------------------------------------------------- |
| `just check`               | Ejecuta `check-lua`, `fmt-check` y `test`                                 |
| `just test`                | Ejecuta la suite headless (`tests/run.lua`) con `groff` y `pdfmom` reales |
| `just check-lua`           | Valida sintaxis Lua de `groff.nvim/` y `tests/`                           |
| `just fmt`                 | Formatea la documentación Markdown con `deno fmt`                         |
| `just fmt-check`           | Comprueba el formato Markdown sin modificar archivos                      |
| `just check-deps`          | Verifica `nvim`, `groff`, `pdfmom`, preprocesadores, `deno` y visores     |
| `just helptags`            | Regenera las etiquetas de ayuda Vim (`groff.nvim/doc/tags`)               |
| `just try [archivo]`       | Abre tu Neovim habitual (LazyVim) cargando el `groff.nvim` local          |
| `just try-clean [archivo]` | Abre una sesión aislada (`-u NONE`) con `virtual_text` y ayudas activas   |

Por ejemplo, puedes probar los documentos de ejemplo directamente con:

```bash
just try examples/guia_groff_nvim.ms
just try-clean examples/guia_groff_nvim.mom
```
