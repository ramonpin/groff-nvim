# Guía de Implementación: `groff.nvim`

Este documento especifica las decisiones de diseño y los pasos de implementación
para desarrollar **`groff.nvim`**, un plugin de Neovim compatible con
**LazyVim** orientado a la edición, validación y compilación de documentos
`groff` con soporte para los paquetes de macros `ms` y `mom`, así como los
preprocesadores `tbl`, `eqn` y `pic`.

---

## 1. Decisiones de Arquitectura

### 1.1. Detección de macro-paquetes por extensión (`vim.filetype.add`)

- **Decisión:** Utilizar la extensión del archivo (`.ms` y `.mom`) mediante
  `vim.filetype.add` para asignar `filetype = "groff"` y registrar el paquete de
  macros en la variable local del buffer `vim.b[bufnr].groff_macro`. En LazyVim,
  además, esta regla se declara en `init` del spec para sobrescribir el mapeo
  nativo de Neovim (`.ms` -> `xmath`) antes de la carga perezosa por
  `ft = "groff"`.
- **Justificación:** Evita heurísticas costosas o ambiguas sobre el contenido
  del buffer antes de que el usuario haya escrito las primeras macros,
  manteniendo al mismo tiempo un único `filetype` (`groff`) para compartir
  sintaxis, autocomandos y atajos de teclado.

### 1.2. Compilación asíncrona y escritura atómica (`vim.system`)

- **Decisión:** Emplear la API nativa `vim.system()` (Neovim `>= 0.10`) con
  `text = false` para capturar el flujo binario PDF desde `stdout`, escribirlo
  en un archivo temporal en el mismo directorio y renombrarlo atómicamente
  (`vim.uv.fs_rename`) hacia `<nombre>.pdf`, descartando resultados de
  compilaciones obsoletas mediante un contador por buffer.
- **Justificación:**
  - No bloquea el hilo principal de la interfaz de Neovim durante compilaciones
    largas o con múltiples pasadas.
  - El modo binario (`text = false`) evita la corrupción de bytes por conversión
    automática de saltos de línea (`\r\n` / `\n`).
  - La escritura atómica evita que visores con vigilancia por `inotify` (como
    `sioyek`) lean un PDF parcialmente escrito.

### 1.3. Selección de motor y advertencias por paquete

- **Decisión:** Despachar `pdfmom` para archivos `.mom` (con
  `warning_args = { "-ww", "-Wreg", "-Wmac" }`) y `groff -ms -Tpdf` para
  archivos `.ms` (con `warning_args = { "-ww" }`).
- **Justificación:** El paquete `mom` requiere múltiples pasadas para resolver
  tablas de contenidos, referencias cruzadas y encabezados dinámicos; `pdfmom`
  automatiza este ciclo de forma nativa aceptando los mismos flags de
  preprocesador (`-t`, `-e`, `-p`) y codificación (`-Kutf8`) que `groff`.
  Inhibir `-Wreg` y `-Wmac` en `mom` evita cientos de falsos positivos internos
  emitidos por `om.tmac` en GNU groff 1.23.

### 1.4. Registro declarativo y extensible de preprocesadores

- **Decisión:** Centralizar la detección de filtros en una tabla declarativa
  (`config.filters`) donde cada entrada asocia un identificador con su flag de
  línea de comandos y sus patrones Lua de apertura/cierre usando fronteras
  (`^%.TS%f[%s%z]`, `^%.EQ%f[%s%z]`, `^%.PS%f[%s%z]`).
- **Justificación:** Desacopla el escaneo del buffer de la lógica de
  construcción de comandos, soporta argumentos tras la macro (como `.TS H` en
  tablas multipágina) y evita falsos positivos (`.TSX`, `.EQN`, `.PS1`).
  Incorporar futuros filtros (`grap`, `refer`, `soelim`) únicamente requiere
  añadir una entrada a la configuración.

### 1.5. Diagnósticos nativos sin dependencias externas (`vim.diagnostic`)

- **Decisión:** Parsear la salida estándar de errores de GNU `troff` y sus
  preprocesadores (`<tool>:<file>:<lnum>: <severity>: <msg>` y variantes) hacia
  un _namespace_ dedicado (`vim.diagnostic.set`), filtrando archivos externos
  (como `om.tmac`) y deduplicando mensajes repetidos entre pasadas de `pdfmom`.
- **Justificación:** Integra los errores de sintaxis, registros indefinidos y
  fallos de tablas, ecuaciones o diagramas directamente en el flujo visual de
  LazyVim sin requerir servidores LSP externos.

### 1.6. Gestión de visores sin duplicación de instancias (`Sioyek` y `MuPDF`)

- **Decisión:** Implementar estrategias diferenciadas por visor en un módulo
  aislado (`lua/groff/viewer.lua`), verificando previamente `vim.fn.executable`:
  - **Sioyek:** Invocación con `--reuse-window` y actualización pasiva mediante
    vigilancia del sistema de archivos propia del visor.
  - **MuPDF:** Registro en memoria del `PID` asociado a cada ruta normalizada de
    PDF y envío de la señal `SIGHUP` (`vim.uv.kill(pid, "sighup")`) tras cada
    compilación exitosa.
- **Justificación:** Garantiza que el usuario mantenga abierta una única ventana
  del visor conservando la página actual y el nivel de zoom tras guardar
  cambios.

### 1.7. Resaltado de sintaxis embebida (`after/syntax/groff.vim`)

- **Decisión:** Limpiar las regiones básicas `nroffTable`, `nroffEquation` y
  `nroffPicture` definidas por `syntax/nroff.vim` y definir `groffTblBlock`,
  `groffEqnBlock`, `groffPicBlock` y `groffMomMacro` en `after/syntax/groff.vim`
  enlazando con los grupos reales `nroffRequest` y `nroffComment`.
- **Justificación:** Dado que Neovim delega la sintaxis `groff` en
  `syntax/nroff.vim`, `after/syntax/` permite colorear las palabras clave
  internas de cada preprocesador sin depender de grupos inexistentes.

### 1.8. Carga perezosa orientada a LazyVim

- **Decisión:** Configurar el plugin con `ft = "groff"`, vincular todos los
  atajos al prefijo `<localleader>` a nivel de buffer (`buffer = bufnr`) y
  adjuntar atajos/autocomandos también a buffers `groff` ya abiertos cuando
  `setup()` se ejecuta por carga perezosa.
- **Justificación:** Respeta la arquitectura de rendimiento de LazyVim (tiempo
  de arranque cero cuando no se editan documentos `groff`) y evita colisiones
  con los atajos globales de `<leader>`.

### 1.9. Asistencia interactiva de edición (`omnifunc`, `K`, `:GroffHelp` y `:help groff`)

- **Decisión:** Incorporar un catálogo curado de macros y palabras clave
  ([macros.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/macros.lua))
  para `ms`, `mom`, `tbl`, `eqn`, `pic` y peticiones base `roff`, conectado a
  una función `omnifunc` sensible al contexto
  ([complete.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/complete.lua)),
  un módulo de ayuda rápida y documentación flotante `K` / `:GroffDoc` /
  `:GroffHelp`
  ([help.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/help.lua)),
  notificaciones de compilación exitosa (`notify_on_success`), registro opcional
  de grupo en `which-key` y manual vimdoc (`doc/groff.txt`).
- **Justificación:** Ofrece autocompletado (`<C-x><C-o>`), consulta inmediata de
  sintaxis bajo el cursor y descubribilidad de atajos sin depender de servidores
  LSP externos.

---

## 2. Estructura de Directorios

El repositorio mantiene el código del plugin aislado en el subdirectorio
`groff.nvim/` y deja los ejemplos, las pruebas, la automatización (`justfile`) y
la documentación en la raíz:

```text
/
├── groff.nvim/                 # Plugin de Neovim (apuntar aquí desde LazyVim)
│   ├── ftdetect/
│   │   └── groff.lua           # Filetype detection for .ms and .mom
│   ├── after/
│   │   └── syntax/
│   │       └── groff.vim       # Embedded syntax rules for tbl, eqn, pic, and mom
│   ├── doc/
│   │   └── groff.txt           # Vimdoc manual (:help groff)
│   └── lua/
│       └── groff/
│           ├── init.lua        # Public setup(), autocmds, commands, and buffer keymaps
│           ├── config.lua      # Default options and extensible filter registry
│           ├── compiler.lua    # Filter detection, command builder, async atomic compile
│           ├── diagnostics.lua # stderr parser into vim.diagnostic namespace
│           ├── viewer.lua      # Sioyek and MuPDF lifecycle & reload management
│           ├── templates.lua   # Boilerplate templates, snippets, and vim.ui.select picker
│           ├── macros.lua      # Macro/keyword catalog and block context detection
│           ├── complete.lua    # Context-aware omnifunc completion
│           └── help.lua        # Hover doc (K / :GroffDoc) and cheat sheet (:GroffHelp)
├── examples/
│   ├── guia_groff_nvim.ms      # Esta guía en formato ms (con tbl, eqn y pic)
│   └── guia_groff_nvim.mom     # Esta guía en formato mom (con tbl, eqn y pic)
├── tests/
│   └── run.lua                 # Headless unit + real groff/pdfmom integration tests
├── justfile                    # Tareas: check, test, check-lua, fmt, helptags, try, try-clean
├── README.md
└── gu_a_de_implementaci_n_y_arquitectura_de_groff_nvim.md
```

---

## 3. Plan de Implementación Paso a Paso

### Paso 1: Detección de tipos de archivo (`ftdetect/groff.lua`)

Registrar las extensiones `.ms` y `.mom` y guardar el nombre del paquete en el
estado del buffer:

```lua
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
```

### Paso 2: Configuración y registro de filtros (`lua/groff/config.lua`)

Definir la configuración por defecto, los patrones de frontera para
preprocesadores, los argumentos de advertencia por paquete y las plantillas
personalizables:

```lua
local M = {}

M.defaults = {
  viewer = "sioyek", -- "sioyek" | "mupdf"
  compile_on_save = true,
  notify_on_success = true,
  encoding = "utf8",
  warnings = true,

  -- Extensible preprocessor registry
  filters = {
    tbl = {
      flag = "-t",
      start_pattern = "^%.TS%f[%s%z]",
      end_pattern = "^%.TE%f[%s%z]",
    },
    eqn = {
      flag = "-e",
      start_pattern = "^%.EQ%f[%s%z]",
      end_pattern = "^%.EN%f[%s%z]",
    },
    pic = {
      flag = "-p",
      start_pattern = "^%.PS%f[%s%z]",
      end_pattern = "^%.PE%f[%s%z]",
    },
  },

  packages = {
    ms = {
      cmd = "groff",
      args = { "-ms", "-Tpdf" },
      warning_args = { "-ww" },
    },
    mom = {
      cmd = "pdfmom",
      args = {},
      warning_args = { "-ww", "-Wreg", "-Wmac" },
    },
  },

  templates = {},
}

M.options = vim.deepcopy(M.defaults)

---@param opts? table
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", {}, M.defaults, opts or {})
end

return M
```

### Paso 3: Módulo de diagnósticos (`lua/groff/diagnostics.lua`)

Implementar `M.parse`, `M.parse_and_set` y `M.clear` para mapear diagnósticos de
`troff`, `tbl`, `eqn` y `pic` hacia líneas del buffer activo, con normalización
de rutas y deduplicación:

```lua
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
```

_(La implementación completa reside en
[diagnostics.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/diagnostics.lua).)_

### Paso 4: Controlador de visores (`lua/groff/viewer.lua`)

Implementar la apertura y recarga para `sioyek` y `mupdf` validando ejecutables,
normalizando rutas de PDF y limpiando entradas obsoletas de `PID`:

```lua
local config = require("groff.config")

local M = {}

local active_pids = {}
M._active_pids = active_pids
```

_(La implementación completa reside en
[viewer.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/viewer.lua).)_

### Paso 5: Motor de compilación (`lua/groff/compiler.lua`)

Implementar `detect_filter_flags`, `get_pdf_path`, `build_command`, `compile`
(con escritura atómica, control de concurrencia por buffer y notificación
opcional `notify_on_success`) y `view`:

_(La implementación completa reside en
[compiler.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/compiler.lua).)_

### Paso 6: Plantillas y bloques (`lua/groff/templates.lua`)

Definir las plantillas base para `ms`, `mom`, `tbl`, `eqn` y `pic`, permitiendo
overrides en `config.options.templates`, reemplazando la línea actual si está
vacía o insertando debajo si contiene texto, además del selector interactivo
`templates.select()` mediante `vim.ui.select`:

_(La implementación completa reside en
[templates.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/templates.lua).)_

### Paso 7: Punto de entrada y atajos (`lua/groff/init.lua`)

Registrar autocomandos (`FileType` y `BufWritePost` sin duplicados), adjuntar
buffers `groff` ya abiertos, configurar `omnifunc` y el grupo opcional de
`which-key`, y definir `:GroffCompile`, `:GroffView`, `:GroffInsert` (con
argumento opcional), `:GroffDoc`, `:GroffHelp` y los atajos `<localleader>` y
`K`:

_(La implementación completa reside en
[init.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/init.lua).)_

### Paso 8: Resaltado de sintaxis embebida (`after/syntax/groff.vim`)

Limpiar las regiones básicas de `nroff.vim` y definir las regiones para `tbl`,
`eqn`, `pic` y macros de `mom` usando `nroffRequest` y `nroffComment`:

```vim
if exists("b:groff_embedded_syntax")
  finish
endif
let b:groff_embedded_syntax = 1

silent! syntax clear nroffTable
silent! syntax clear nroffEquation
silent! syntax clear nroffPicture

syntax region groffTblBlock matchgroup=nroffRequest start="^\.TS\>" end="^\.TE\>" contains=groffTblOption,groffTblFormat,nroffComment
syntax keyword groffTblOption contained allbox box doublebox center expand tab nospaces linesize delim
syntax match groffTblFormat contained "^[lrcnas^|_ \t]\+\."

syntax region groffEqnBlock matchgroup=nroffRequest start="^\.EQ\>" end="^\.EN\>" contains=groffEqnKeyword,nroffComment
syntax keyword groffEqnKeyword contained delim define ndefine tdefine gsize gfont from to over sup sub sqrt sum int prod inf partial

syntax region groffPicBlock matchgroup=nroffRequest start="^\.PS\>" end="^\.PE\>" contains=groffPicKeyword,groffPicString,nroffComment
syntax keyword groffPicKeyword contained box circle ellipse arc line arrow spline move up down left right wid ht rad diam at with from to then
syntax region groffPicString contained start=+"+ skip=+\\"+ end=+"+

syntax match groffMomMacro "^\.\(TITLE\|SUBTITLE\|AUTHOR\|DOCTYPE\|PRINTSTYLE\|PAPER\|START\|HEADING\|PP\|LIST\|ITEM\|QUOTE\|BLOCKQUOTE\|FOOTNOTE\|TOC\)\>"

highlight default link groffTblOption Type
highlight default link groffTblFormat Special
highlight default link groffEqnKeyword Operator
highlight default link groffPicKeyword Function
highlight default link groffPicString String
highlight default link groffMomMacro Statement
```

### Paso 9: Autocompletado, ayuda rápida y manual (`macros.lua`, `complete.lua`, `help.lua`, `doc/groff.txt`)

- Catálogo de macros y detección de bloque activo (`ms`, `mom`, `tbl`, `eqn`,
  `pic`, `roff`) en
  [macros.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/macros.lua).
- Función `omnifunc` contextual en
  [complete.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/complete.lua).
- Documentación flotante bajo el cursor (`K` / `:GroffDoc`) y hoja de ayuda
  interactiva (`<localleader>?` / `:GroffHelp`) en
  [help.lua](file:///dev/shm/groff-nvim/groff.nvim/lua/groff/help.lua).
- Manual vimdoc (`:help groff`) en
  [groff.txt](file:///dev/shm/groff-nvim/groff.nvim/doc/groff.txt) con etiquetas
  generadas mediante `just helptags`.

---

## 4. Integración en LazyVim

Crear el archivo de especificación `~/.config/nvim/lua/plugins/groff.lua`
incluyendo `init` para registrar `.ms` y `.mom` antes de la carga perezosa por
`ft = "groff"` (Neovim asigna por defecto `.ms` a `xmath`).

### 4.1. Desde GitHub (recomendado)

Como el código del plugin reside en el subdirectorio `groff.nvim/`, `init` añade
`plugin.dir .. "/groff.nvim"` y `plugin.dir .. "/groff.nvim/after"` a
`vim.opt.rtp` además de registrar las extensiones `.ms` y `.mom`:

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

### 4.2. Desde una copia local (desarrollo)

Apuntar `dir` al subdirectorio `groff.nvim/` del repositorio local:

```lua
return {
  {
    dir = "~/proyectos/groff-nvim/groff.nvim",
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
      viewer = "sioyek", -- "sioyek" or "mupdf"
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

---

## 5. Criterios de Verificación

1. **Suite automatizada:** Ejecutar `just check` (o `just test` /
   `nvim --headless -u NONE -l tests/run.lua`) y confirmar que todas las
   comprobaciones de sintaxis Lua, formato y pruebas unitarias/integración
   (`groff` y `pdfmom`) pasan.
2. **Carga perezosa:** Verificar con `:Lazy` que `groff.nvim` permanece inactivo
   al abrir archivos `.lua` o `.md`, y se activa automáticamente al abrir un
   archivo `.ms` o `.mom`.
3. **Detección de paquete:** Confirmar con `:echo b:groff_macro` que devuelve
   `ms` en archivos `.ms` y `mom` en archivos `.mom`.
4. **Preprocesadores y salida PDF:** Insertar un bloque `.TS`/`.TE`, `.EQ`/`.EN`
   o `.PS`/`.PE`, guardar el buffer (`:w`) y verificar que el archivo
   `<nombre>.pdf` se genera en el mismo directorio que el archivo fuente.
5. **Diagnósticos:** Introducir un error intencionado en una tabla o ecuación,
   guardar y verificar que aparece la marca de diagnóstico en la línea exacta
   mediante `vim.diagnostic`.
6. **Visor:** Ejecutar `<localleader>v`, realizar cambios en el texto, guardar
   nuevamente y confirmar que tanto `sioyek` como `mupdf` recargan el documento
   sin abrir ventanas duplicadas.
7. **Asistencia de edición y ejemplos:** Abrir
   `just try examples/guia_groff_nvim.ms` o
   `just try examples/guia_groff_nvim.mom`, pulsar `<localleader>?` (`\?`) para
   ver el estado y los atajos, pulsar `K` sobre una macro (por ejemplo `.NH`,
   `.HEADING` o `allbox`), probar `<C-x><C-o>` en modo Insertar y abrir
   `:help groff`.

---

## Apéndice A: Atajos del Plugin

Todos los atajos se registran a nivel de buffer cuando `filetype=groff`
(`<localleader>` por defecto es `\`):

| Modo                 | Atajo             | Acción                                                            |
| -------------------- | ----------------- | ----------------------------------------------------------------- |
| Normal               | `<localleader>c`  | Compila el buffer actual a PDF (`:GroffCompile`)                  |
| Normal               | `<localleader>v`  | Abre el PDF en el visor o compila si no existe (`:GroffView`)     |
| Normal               | `<localleader>it` | Inserta plantilla `tbl` (`.TS` / `.TE`)                           |
| Normal               | `<localleader>ie` | Inserta plantilla `eqn` (`.EQ` / `.EN`)                           |
| Normal               | `<localleader>ip` | Inserta plantilla `pic` (`.PS` / `.PE`)                           |
| Normal               | `<localleader>id` | Inserta cabecera de documento (`ms` o `mom`)                      |
| Normal               | `<localleader>is` | Abre selector interactivo de plantillas (`:GroffInsert`)          |
| Normal               | `<localleader>?`  | Abre ventana flotante de ayuda y estado (`:GroffHelp`)            |
| Normal               | `K`               | Documentación flotante de la macro bajo el cursor (`:GroffDoc`)   |
| Insertar             | `<C-x><C-o>`      | Autocompletado contextual (`omnifunc`) de macros y palabras clave |
| Ventana `:GroffHelp` | `q` / `<Esc>`     | Cierra la ventana flotante de ayuda                               |
