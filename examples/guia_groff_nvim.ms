.\" Guía de Implementación de groff.nvim (formato -ms)
.TL
Guía de Implementación:
.CW groff.nvim
.AU
Proyecto groff.nvim
.AB no
Este documento especifica las decisiones de diseño y los pasos de implementación
para desarrollar
.CW groff.nvim ,
un plugin de Neovim compatible con
.B LazyVim
orientado a la edición, validación y compilación de documentos
.CW groff
con soporte para los paquetes de macros
.CW ms
y
.CW mom ,
así como los preprocesadores
.CW tbl ,
.CW eqn
y
.CW pic .
.AE
.NH 1
Decisiones de Arquitectura
.NH 2
Detección de macro-paquetes por extensión (\f[CW]vim.filetype.add\f[])
.IP \(bu 2
.B Decisión:
Utilizar la extensión del archivo (\f[CW].ms\f[] y \f[CW].mom\f[]) mediante
.CW vim.filetype.add
para asignar
.CW "filetype = \"groff\""
y registrar el paquete de macros en la variable local del buffer
.CW vim.b[bufnr].groff_macro .
En LazyVim, además, esta regla se declara en
.CW init
del spec para sobrescribir el mapeo nativo de Neovim (\f[CW].ms\f[] ->
.CW xmath )
antes de la carga perezosa por
.CW "ft = \"groff\"" .
.IP \(bu 2
.B Justificación:
Evita heurísticas costosas o ambiguas sobre el contenido del buffer antes de
que el usuario haya escrito las primeras macros, manteniendo al mismo tiempo un
único
.CW filetype
(\f[CW]groff\f[]) para compartir sintaxis, autocomandos y atajos de teclado.
.NH 2
Compilación asíncrona y escritura atómica (\f[CW]vim.system\f[])
.IP \(bu 2
.B Decisión:
Emplear la API nativa
.CW vim.system()
(Neovim >= 0.10) con
.CW "text = false"
para capturar el flujo binario PDF desde
.CW stdout ,
escribirlo en un archivo temporal en el mismo directorio y renombrarlo
atómicamente (\f[CW]vim.uv.fs_rename\f[]) hacia
.CW <nombre>.pdf ,
descartando resultados de compilaciones obsoletas mediante un contador por
buffer.
.IP \(bu 2
.B Justificación:
.RS
.IP \(bu 2
No bloquea el hilo principal de la interfaz de Neovim durante compilaciones
largas o con múltiples pasadas.
.IP \(bu 2
El modo binario (\f[CW]text = false\f[]) evita la corrupción de bytes por
conversión automática de saltos de línea (\f[CW]\er\en\f[] / \f[CW]\en\f[]).
.IP \(bu 2
La escritura atómica evita que visores con vigilancia por
.CW inotify
(como
.CW sioyek )
lean un PDF parcialmente escrito.
.RE
.NH 2
Selección de motor y advertencias por paquete
.IP \(bu 2
.B Decisión:
Despachar
.CW pdfmom
para archivos
.CW .mom
(con
.CW "warning_args = { \"-ww\", \"-Wreg\", \"-Wmac\" }" )
y
.CW "groff -ms -Tpdf"
para archivos
.CW .ms
(con
.CW "warning_args = { \"-ww\" }" ).
.IP \(bu 2
.B Justificación:
El paquete
.CW mom
requiere múltiples pasadas para resolver tablas de contenidos, referencias
cruzadas y encabezados dinámicos;
.CW pdfmom
automatiza este ciclo de forma nativa aceptando los mismos flags de
preprocesador (\f[CW]-t\f[], \f[CW]-e\f[], \f[CW]-p\f[]) y codificación
(\f[CW]-Kutf8\f[]) que
.CW groff .
Inhibir
.CW -Wreg
y
.CW -Wmac
en
.CW mom
evita cientos de falsos positivos internos emitidos por
.CW om.tmac
en GNU groff 1.23.
.NH 2
Registro declarativo y extensible de preprocesadores
.IP \(bu 2
.B Decisión:
Centralizar la detección de filtros en una tabla declarativa
(\f[CW]config.filters\f[]) donde cada entrada asocia un identificador con su
flag de línea de comandos y sus patrones Lua de apertura/cierre usando
fronteras (\f[CW]^%.TS%f[%s%z]\f[], \f[CW]^%.EQ%f[%s%z]\f[],
\f[CW]^%.PS%f[%s%z]\f[]).
.IP \(bu 2
.B Justificación:
Desacopla el escaneo del buffer de la lógica de construcción de comandos,
soporta argumentos tras la macro (como
.CW ".TS H"
en tablas multipágina) y evita falsos positivos (\f[CW].TSX\f[],
.CW .EQN ,
.CW .PS1 ).
Incorporar futuros filtros (\f[CW]grap\f[], \f[CW]refer\f[], \f[CW]soelim\f[])
únicamente requiere añadir una entrada a la configuración.
.LP
A modo de demostración en vivo de detección automática de preprocesadores
(\f[CW]-e\f[]), el bloque siguiente se renderiza con
.CW eqn :
.EQ
sum from i=1 to n i = { n ( n + 1 ) } over 2
.EN
.NH 2
Diagnósticos nativos sin dependencias externas (\f[CW]vim.diagnostic\f[])
.IP \(bu 2
.B Decisión:
Parsear la salida estándar de errores de GNU
.CW troff
y sus preprocesadores (\f[CW]<tool>:<file>:<lnum>: <severity>: <msg>\f[] y
variantes) hacia un
.I namespace
dedicado (\f[CW]vim.diagnostic.set\f[]), filtrando archivos externos (como
.CW om.tmac )
y deduplicando mensajes repetidos entre pasadas de
.CW pdfmom .
.IP \(bu 2
.B Justificación:
Integra los errores de sintaxis, registros indefinidos y fallos de tablas,
ecuaciones o diagramas directamente en el flujo visual de LazyVim sin requerir
servidores LSP externos.
.NH 2
Gestión de visores sin duplicación de instancias (Sioyek y MuPDF)
.IP \(bu 2
.B Decisión:
Implementar estrategias diferenciadas por visor en un módulo aislado
(\f[CW]lua/groff/viewer.lua\f[]), verificando previamente
.CW vim.fn.executable :
.RS
.IP \(bu 2
.B Sioyek:
Invocación con
.CW --reuse-window
y actualización pasiva mediante vigilancia del sistema de archivos propia del
visor.
.IP \(bu 2
.B MuPDF:
Registro en memoria del
.CW PID
asociado a cada ruta normalizada de PDF y envío de la señal
.CW SIGHUP
(\f[CW]vim.uv.kill(pid, "sighup")\f[]) tras cada compilación exitosa.
.RE
.IP \(bu 2
.B Justificación:
Garantiza que el usuario mantenga abierta una única ventana del visor conservando
la página actual y el nivel de zoom tras guardar cambios.
.NH 2
Resaltado de sintaxis embebida (\f[CW]after/syntax/groff.vim\f[])
.IP \(bu 2
.B Decisión:
Limpiar las regiones básicas
.CW nroffTable ,
.CW nroffEquation
y
.CW nroffPicture
definidas por
.CW syntax/nroff.vim
y definir
.CW groffTblBlock ,
.CW groffEqnBlock ,
.CW groffPicBlock
y
.CW groffMomMacro
en
.CW after/syntax/groff.vim
enlazando con los grupos reales
.CW nroffRequest
y
.CW nroffComment .
.IP \(bu 2
.B Justificación:
Dado que Neovim delega la sintaxis
.CW groff
en
.CW syntax/nroff.vim ,
.CW after/syntax/
permite colorear las palabras clave internas de cada preprocesador sin depender
de grupos inexistentes.
.NH 2
Carga perezosa orientada a LazyVim
.IP \(bu 2
.B Decisión:
Configurar el plugin con
.CW "ft = \"groff\"" ,
vincular todos los atajos al prefijo
.CW <localleader>
a nivel de buffer (\f[CW]buffer = bufnr\f[]) y adjuntar atajos/autocomandos
también a buffers
.CW groff
ya abiertos cuando
.CW setup()
se ejecuta por carga perezosa.
.IP \(bu 2
.B Justificación:
Respeta la arquitectura de rendimiento de LazyVim (tiempo de arranque cero
cuando no se editan documentos
.CW groff )
y evita colisiones con los atajos globales de
.CW <leader> .
.NH 2
Asistencia interactiva de edición (\f[CW]omnifunc\f[], \f[CW]K\f[], \f[CW]:GroffHelp\f[] y \f[CW]:help groff\f[])
.IP \(bu 2
.B Decisión:
Incorporar un catálogo curado de macros y palabras clave
(\f[CW]macros.lua\f[]) para
.CW ms ,
.CW mom ,
.CW tbl ,
.CW eqn ,
.CW pic
y peticiones base
.CW roff ,
conectado a una función
.CW omnifunc
sensible al contexto (\f[CW]complete.lua\f[]), un módulo de ayuda rápida y
documentación flotante
.CW K
/
.CW :GroffDoc
/
.CW :GroffHelp
(\f[CW]help.lua\f[]), notificaciones de compilación exitosa
(\f[CW]notify_on_success\f[]), registro opcional de grupo en
.CW which-key
y manual vimdoc (\f[CW]doc/groff.txt\f[]).
.IP \(bu 2
.B Justificación:
Ofrece autocompletado (\f[CW]<C-x><C-o>\f[]), consulta inmediata de sintaxis
bajo el cursor y descubribilidad de atajos sin depender de servidores LSP
externos.
.LP
Flujo completo de compilación del plugin (renderizado con
.CW pic ):
.PS
box "Buffer" ".ms / .mom" wid 1.05 ht 0.5
arrow right 0.28
box "Filtros" "-t -e -p" wid 1.05 ht 0.5
arrow right 0.28
box "Motor" "groff / pdfmom" wid 1.15 ht 0.5
arrow right 0.28
box "Salida" "PDF + Diag." wid 1.05 ht 0.5
.PE
.NH 1
Estructura de Directorios
.LP
El repositorio mantiene el código del plugin aislado en el subdirectorio
.CW groff.nvim/
y deja los ejemplos, las pruebas, la automatización (\f[CW]justfile\f[]) y la
documentación en la raíz:
.TS H
allbox tab(|);
cb cb
lfC l.
Ruta|Responsabilidad
.TH
groff.nvim/ftdetect/groff.lua|Detección de extensiones .ms y .mom
groff.nvim/after/syntax/groff.vim|Sintaxis embebida para tbl, eqn, pic y mom
groff.nvim/doc/groff.txt|Manual vimdoc (:help groff)
groff.nvim/lua/groff/init.lua|setup(), autocomandos, comandos y atajos
groff.nvim/lua/groff/config.lua|Opciones por defecto y registro de filtros
groff.nvim/lua/groff/compiler.lua|Detección de filtros y compilación asíncrona
groff.nvim/lua/groff/diagnostics.lua|Parser de stderr hacia vim.diagnostic
groff.nvim/lua/groff/viewer.lua|Gestión de ciclo de vida de Sioyek y MuPDF
groff.nvim/lua/groff/templates.lua|Plantillas base y selector vim.ui.select
groff.nvim/lua/groff/macros.lua|Catálogo de macros y detección de contexto
groff.nvim/lua/groff/complete.lua|Autocompletado omnifunc contextual
groff.nvim/lua/groff/help.lua|Documentación K/:GroffDoc y :GroffHelp
examples/guia_groff_nvim.ms|Esta guía en formato ms (tbl, eqn y pic)
examples/guia_groff_nvim.mom|Esta guía en formato mom (tbl, eqn y pic)
tests/run.lua|Suite headless unitaria y de integración real
justfile|Recetas check, test, check-lua, fmt, helptags y try
README.md|Documentación e integración en LazyVim
.TE
.NH 1
Plan de Implementación Paso a Paso
.NH 2
Paso 1: Detección de tipos de archivo (\f[CW]ftdetect/groff.lua\f[])
.LP
Registrar las extensiones
.CW .ms
y
.CW .mom
y guardar el nombre del paquete en el estado del buffer:
.LP
.in +2n
.nf
.fam C
.ps -1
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
.ps +1
.fam
.fi
.in -2n
.NH 2
Paso 2: Configuración y registro de filtros (\f[CW]lua/groff/config.lua\f[])
.LP
Definir la configuración por defecto, los patrones de frontera para
preprocesadores, los argumentos de advertencia por paquete y las plantillas
personalizables:
.LP
.in +2n
.nf
.fam C
.ps -1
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
.ps +1
.fam
.fi
.in -2n
.NH 2
Paso 3: Módulo de diagnósticos (\f[CW]lua/groff/diagnostics.lua\f[])
.LP
Implementar
.CW M.parse ,
.CW M.parse_and_set
y
.CW M.clear
para mapear diagnósticos de
.CW troff ,
.CW tbl ,
.CW eqn
y
.CW pic
hacia líneas del buffer activo, con normalización de rutas y deduplicación:
.LP
.in +2n
.nf
.fam C
.ps -1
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
  if file:sub(1, 1) == "/" or file:match("^%a:[/\e\e]") then
    return vim.fs.normalize(file) == buf_full
  end
  return vim.fn.fnamemodify(file, ":t") == buf_tail
end
.ps +1
.fam
.fi
.in -2n
.NH 2
Paso 4: Controlador de visores (\f[CW]lua/groff/viewer.lua\f[])
.LP
Implementar la apertura y recarga para
.CW sioyek
y
.CW mupdf
validando ejecutables, normalizando rutas de PDF y limpiando entradas obsoletas
de
.CW PID :
.LP
.in +2n
.nf
.fam C
.ps -1
local config = require("groff.config")

local M = {}

local active_pids = {}
M._active_pids = active_pids
.ps +1
.fam
.fi
.in -2n
.NH 2
Paso 5: Motor de compilación (\f[CW]lua/groff/compiler.lua\f[])
.LP
Implementar
.CW detect_filter_flags ,
.CW get_pdf_path ,
.CW build_command ,
.CW compile
(con escritura atómica, control de concurrencia por buffer y notificación
opcional
.CW notify_on_success )
y
.CW view
en
.CW groff.nvim/lua/groff/compiler.lua .
.NH 2
Paso 6: Plantillas y bloques (\f[CW]lua/groff/templates.lua\f[])
.LP
Definir las plantillas base para
.CW ms ,
.CW mom ,
.CW tbl ,
.CW eqn
y
.CW pic ,
permitiendo sobrescrituras en
.CW config.options.templates ,
reemplazando la línea actual si está vacía o insertando debajo si contiene
texto, además del selector interactivo
.CW templates.select()
mediante
.CW vim.ui.select .
.NH 2
Paso 7: Punto de entrada y atajos (\f[CW]lua/groff/init.lua\f[])
.LP
Registrar autocomandos (\f[CW]FileType\f[] y
.CW BufWritePost
sin duplicados), adjuntar buffers
.CW groff
ya abiertos, configurar
.CW omnifunc
y el grupo opcional de
.CW which-key ,
y definir
.CW :GroffCompile ,
.CW :GroffView ,
.CW :GroffInsert
(con argumento opcional),
.CW :GroffDoc ,
.CW :GroffHelp
y los atajos
.CW <localleader>
y
.CW K .
.NH 2
Paso 8: Resaltado de sintaxis embebida (\f[CW]after/syntax/groff.vim\f[])
.LP
Limpiar las regiones básicas de
.CW nroff.vim
y definir las regiones para
.CW tbl ,
.CW eqn ,
.CW pic
y macros de
.CW mom
usando
.CW nroffRequest
y
.CW nroffComment :
.LP
.in +2n
.nf
.fam C
.ps -1
if exists("b:groff_embedded_syntax")
  finish
endif
let b:groff_embedded_syntax = 1

silent! syntax clear nroffTable
silent! syntax clear nroffEquation
silent! syntax clear nroffPicture

syntax region groffTblBlock matchgroup=nroffRequest start="^\e.TS\e>" end="^\e.TE\e>" contains=groffTblOption,groffTblFormat,nroffComment
syntax keyword groffTblOption contained allbox box doublebox center expand tab nospaces linesize delim
syntax match groffTblFormat contained "^[lrcnas^|_ \et]\e+\e."

syntax region groffEqnBlock matchgroup=nroffRequest start="^\e.EQ\e>" end="^\e.EN\e>" contains=groffEqnKeyword,nroffComment
syntax keyword groffEqnKeyword contained delim define ndefine tdefine gsize gfont from to over sup sub sqrt sum int prod inf partial

syntax region groffPicBlock matchgroup=nroffRequest start="^\e.PS\e>" end="^\e.PE\e>" contains=groffPicKeyword,groffPicString,nroffComment
syntax keyword groffPicKeyword contained box circle ellipse arc line arrow spline move up down left right wid ht rad diam at with from to then
syntax region groffPicString contained start=+"+ skip=+\e\e"+ end=+"+

syntax match groffMomMacro "^\e.\e(TITLE\e|SUBTITLE\e|AUTHOR\e|DOCTYPE\e|PRINTSTYLE\e|PAPER\e|START\e|HEADING\e|PP\e|LIST\e|ITEM\e|QUOTE\e|BLOCKQUOTE\e|FOOTNOTE\e|TOC\e)\e>"

highlight default link groffTblOption Type
highlight default link groffTblFormat Special
highlight default link groffEqnKeyword Operator
highlight default link groffPicKeyword Function
highlight default link groffPicString String
highlight default link groffMomMacro Statement
.ps +1
.fam
.fi
.in -2n
.NH 2
Paso 9: Autocompletado, ayuda rápida y manual (\f[CW]macros.lua\f[], \f[CW]complete.lua\f[], \f[CW]help.lua\f[], \f[CW]doc/groff.txt\f[])
.IP \(bu 2
Catálogo de macros y detección de bloque activo (\f[CW]ms\f[], \f[CW]mom\f[],
.CW tbl ,
.CW eqn ,
.CW pic ,
.CW roff )
en
.CW groff.nvim/lua/groff/macros.lua .
.IP \(bu 2
Función
.CW omnifunc
contextual en
.CW groff.nvim/lua/groff/complete.lua .
.IP \(bu 2
Documentación flotante bajo el cursor (\f[CW]K\f[] / \f[CW]:GroffDoc\f[]) y hoja
de ayuda interactiva (\f[CW]<localleader>?\f[] / \f[CW]:GroffHelp\f[]) en
.CW groff.nvim/lua/groff/help.lua .
.IP \(bu 2
Manual vimdoc (\f[CW]:help groff\f[]) en
.CW groff.nvim/doc/groff.txt
con etiquetas generadas mediante
.CW "just helptags" .
.NH 1
Integración en LazyVim
.LP
Crear el archivo de especificación
.CW ~/.config/nvim/lua/plugins/groff.lua
incluyendo
.CW init
para registrar
.CW .ms
y
.CW .mom
antes de la carga perezosa por
.CW "ft = \"groff\""
(Neovim asigna por defecto
.CW .ms
a
.CW xmath ).
.NH 2
Desde GitHub (recomendado)
.LP
Como el código del plugin reside en el subdirectorio
.CW groff.nvim/ ,
.CW init
añade
.CW "plugin.dir .. \"/groff.nvim\""
y
.CW "plugin.dir .. \"/groff.nvim/after\""
a
.CW vim.opt.rtp
además de registrar las extensiones
.CW .ms
y
.CW .mom :
.LP
.in +2n
.nf
.fam C
.ps -1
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
.ps +1
.fam
.fi
.in -2n
.NH 2
Desde una copia local (desarrollo)
.LP
Apuntar
.CW dir
al subdirectorio
.CW groff.nvim/
del repositorio local:
.LP
.in +2n
.nf
.fam C
.ps -1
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
.ps +1
.fam
.fi
.in -2n
.NH 1
Criterios de Verificación
.IP 1. 3
.B "Suite automatizada:"
Ejecutar
.CW "just check"
(o
.CW "just test"
/
.CW "nvim --headless -u NONE -l tests/run.lua" )
y confirmar que todas las comprobaciones de sintaxis Lua, formato y pruebas
unitarias/integración (\f[CW]groff\f[] y \f[CW]pdfmom\f[]) pasan.
.IP 2. 3
.B "Carga perezosa:"
Verificar con
.CW :Lazy
que
.CW groff.nvim
permanece inactivo al abrir archivos
.CW .lua
o
.CW .md ,
y se activa automáticamente al abrir un archivo
.CW .ms
o
.CW .mom .
.IP 3. 3
.B "Detección de paquete:"
Confirmar con
.CW ":echo b:groff_macro"
que devuelve
.CW ms
en archivos
.CW .ms
y
.CW mom
en archivos
.CW .mom .
.IP 4. 3
.B "Preprocesadores y salida PDF:"
Insertar un bloque
\f[CW].TS\f[]/\f[CW].TE\f[],
\f[CW].EQ\f[]/\f[CW].EN\f[]
o
\f[CW].PS\f[]/\f[CW].PE\f[],
guardar el buffer (\f[CW]:w\f[]) y verificar que el archivo
.CW <nombre>.pdf
se genera en el mismo directorio que el archivo fuente.
.IP 5. 3
.B Diagnósticos:
Introducir un error intencionado en una tabla o ecuación, guardar y verificar
que aparece la marca de diagnóstico en la línea exacta mediante
.CW vim.diagnostic .
.IP 6. 3
.B Visor:
Ejecutar
.CW <localleader>v ,
realizar cambios en el texto, guardar nuevamente y confirmar que tanto
.CW sioyek
como
.CW mupdf
recargan el documento sin abrir ventanas duplicadas.
.IP 7. 3
.B "Asistencia de edición y ejemplos:"
Abrir
.CW "just try examples/guia_groff_nvim.ms"
o
.CW "just try examples/guia_groff_nvim.mom" ,
pulsar
.CW <localleader>?
(\f[CW]\e?\f[]) para ver el estado y los atajos, pulsar
.CW K
sobre una macro (por ejemplo
.CW .NH ,
.CW .HEADING
o
.CW allbox ),
probar
.CW <C-x><C-o>
en modo Insertar y abrir
.CW ":help groff" .
.SH
Apéndice A: Atajos del Plugin
.LP
Todos los atajos se registran a nivel de buffer cuando
.CW filetype=groff
(\f[CW]<localleader>\f[] por defecto es \f[CW]\e\f[]):
.TS H
allbox tab(|);
cb cb cb
l lfC l.
Modo|Atajo|Acción
.TH
Normal|<localleader>c|Compila el buffer actual a PDF (:GroffCompile)
Normal|<localleader>v|Abre el PDF en el visor o compila (:GroffView)
Normal|<localleader>it|Inserta plantilla tbl (.TS / .TE)
Normal|<localleader>ie|Inserta plantilla eqn (.EQ / .EN)
Normal|<localleader>ip|Inserta plantilla pic (.PS / .PE)
Normal|<localleader>id|Inserta cabecera de documento (ms o mom)
Normal|<localleader>is|Selector interactivo de plantillas (:GroffInsert)
Normal|<localleader>?|Ventana flotante de ayuda y estado (:GroffHelp)
Normal|K|Documentación de la macro bajo el cursor (:GroffDoc)
Insertar|<C-x><C-o>|Autocompletado contextual (omnifunc)
Ventana :GroffHelp|q / <Esc>|Cierra la ventana flotante de ayuda
.TE
