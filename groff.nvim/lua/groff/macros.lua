local config = require("groff.config")

local M = {}

---@class GroffMacroEntry
---@field name string
---@field usage string
---@field doc string
---@field category? string

M.sets = {
  ms = {
    { name = ".TL", usage = ".TL\n<Título>", doc = "Título del documento (ms)." },
    { name = ".AU", usage = ".AU\n<Autor>", doc = "Autor del documento (ms)." },
    { name = ".AI", usage = ".AI\n<Institución>", doc = "Institución o afiliación del autor (ms)." },
    { name = ".AB", usage = ".AB [no]\n<Texto>\n.AE", doc = "Inicio de resumen/abstract; usa 'no' para omitir la cabecera ABSTRACT." },
    { name = ".AE", usage = ".AE", doc = "Fin del bloque de resumen (ms)." },
    { name = ".RP", usage = ".RP [no]", doc = "Formato portada/informe; 'no' evita repetir título en página 1." },
    { name = ".NH", usage = ".NH [nivel]\n<Encabezado>", doc = "Encabezado numerado (nivel 1, 2, 3...) en ms." },
    { name = ".SH", usage = ".SH [nivel]\n<Encabezado>", doc = "Encabezado sin numerar en ms." },
    { name = ".LP", usage = ".LP", doc = "Párrafo alineado a la izquierda sin sangría inicial." },
    { name = ".PP", usage = ".PP", doc = "Párrafo con sangría en la primera línea." },
    { name = ".IP", usage = ".IP [marca] [sangría]", doc = "Párrafo con sangría francesa o viñeta (ej. .IP \\(bu 2)." },
    { name = ".RS", usage = ".RS", doc = "Incrementa el nivel de sangría relativa (listas anidadas)." },
    { name = ".RE", usage = ".RE", doc = "Restaura el nivel de sangría anterior tras .RS." },
    { name = ".QP", usage = ".QP", doc = "Párrafo de cita sangrado a izquierda y derecha." },
    { name = ".QS", usage = ".QS", doc = "Inicio de bloque de cita multipárrafo." },
    { name = ".QE", usage = ".QE", doc = "Fin de bloque de cita .QS." },
    { name = ".B", usage = ".B [texto] [sufijo] [prefijo]", doc = "Fuente en negrita (usa comillas para varias palabras)." },
    { name = ".I", usage = ".I [texto] [sufijo] [prefijo]", doc = "Fuente en cursiva." },
    { name = ".BI", usage = ".BI [texto] [sufijo] [prefijo]", doc = "Fuente en negrita cursiva." },
    { name = ".CW", usage = ".CW [texto] [sufijo] [prefijo]", doc = "Fuente monoespaciada (código en línea)." },
    { name = ".R", usage = ".R [texto]", doc = "Restaura fuente romana normal." },
    { name = ".UL", usage = ".UL [texto] [sufijo]", doc = "Texto subrayado." },
    { name = ".BX", usage = ".BX [texto]", doc = "Texto enmarcado en un recuadro." },
    { name = ".DS", usage = ".DS [L|I|C|B]\n...\n.DE", doc = "Inicio de display sin relleno (izquierda, sangrado, centrado, bloque)." },
    { name = ".DE", usage = ".DE", doc = "Fin de display .DS / .LD / .ID / .CD / .RD." },
    { name = ".LD", usage = ".LD", doc = "Display alineado a la izquierda." },
    { name = ".ID", usage = ".ID", doc = "Display con sangría." },
    { name = ".CD", usage = ".CD", doc = "Display centrado." },
    { name = ".RD", usage = ".RD", doc = "Display alineado a la derecha." },
    { name = ".FS", usage = ".FS\n<Nota>\n.FE", doc = "Inicio de nota al pie (ms)." },
    { name = ".FE", usage = ".FE", doc = "Fin de nota al pie (ms)." },
    { name = ".KS", usage = ".KS\n...\n.KE", doc = "Mantiene el bloque unido en la misma página (keep)." },
    { name = ".KE", usage = ".KE", doc = "Fin de keep .KS / .KF." },
    { name = ".KF", usage = ".KF\n...\n.KE", doc = "Keep flotante: mueve el bloque si no cabe sin dejar huecos." },
    { name = ".B1", usage = ".B1\n...\n.B2", doc = "Inicio de bloque recuadrado." },
    { name = ".B2", usage = ".B2", doc = "Fin de bloque recuadrado .B1." },
    { name = ".TC", usage = ".TC [no]", doc = "Imprime tabla de contenidos acumulada con .XS/.XE." },
    { name = ".XS", usage = ".XS [pág]\n...\n.XE", doc = "Inicia una entrada de tabla de contenidos." },
    { name = ".XE", usage = ".XE", doc = "Finaliza una entrada de tabla de contenidos .XS." },
    { name = ".PX", usage = ".PX [no]", doc = "Imprime la tabla de contenidos en la posición actual." },
    { name = ".MC", usage = ".MC [ancho] [espacio]", doc = "Modo multicolumna en ms." },
    { name = ".1C", usage = ".1C", doc = "Vuelve a una sola columna." },
    { name = ".2C", usage = ".2C", doc = "Cambia a diseño de dos columnas." },
    { name = ".TS", usage = ".TS [H]\n<opciones>;\n<formato>.\n<datos>\n.TE", doc = "Inicio de tabla (preprocesador tbl). Usa H para cabecera multipágina." },
    { name = ".TH", usage = ".TH", doc = "Marca el fin de la cabecera repetible dentro de .TS H." },
    { name = ".TE", usage = ".TE", doc = "Fin de tabla tbl." },
    { name = ".EQ", usage = ".EQ [L|I|C] [etiqueta]\n<ecuación>\n.EN", doc = "Inicio de bloque matemático (preprocesador eqn)." },
    { name = ".EN", usage = ".EN", doc = "Fin de bloque eqn." },
    { name = ".PS", usage = ".PS [ancho] [alto]\n<diagrama>\n.PE", doc = "Inicio de diagrama vectorial (preprocesador pic)." },
    { name = ".PE", usage = ".PE", doc = "Fin de diagrama pic." },
  },
  mom = {
    { name = ".TITLE", usage = '.TITLE "<Título>"', doc = "Define el título del documento (mom)." },
    { name = ".SUBTITLE", usage = '.SUBTITLE "<Subtítulo>"', doc = "Define el subtítulo del documento (mom)." },
    { name = ".AUTHOR", usage = '.AUTHOR "<Autor>"', doc = "Define el autor del documento (mom)." },
    { name = ".CHAPTER", usage = ".CHAPTER <número>", doc = "Define el número de capítulo." },
    { name = ".CHAPTER_TITLE", usage = '.CHAPTER_TITLE "<Título>"', doc = "Define el título del capítulo." },
    { name = ".DOCTYPE", usage = ".DOCTYPE DEFAULT|CHAPTER|NAMED|LETTER|SLIDES", doc = "Tipo de documento en mom." },
    { name = ".PRINTSTYLE", usage = ".PRINTSTYLE TYPESET|TYPEWRITE", doc = "Estilo tipográfico de impresión (PDF profesional vs máquina de escribir)." },
    { name = ".PAPER", usage = ".PAPER A4|A5|LETTER|LEGAL|...", doc = "Tamaño de página del documento." },
    { name = ".DOCHEADER", usage = ".DOCHEADER [OFF]", doc = "Activa o desactiva la cabecera automática al inicio." },
    { name = ".START", usage = ".START", doc = "Inicia la composición del cuerpo del documento tras los metadatos." },
    { name = ".HEADING", usage = '.HEADING <nivel> [NAMED id] "<Texto>"', doc = "Encabezado de sección (nivel 1, 2, 3...) con marcador PDF automático." },
    { name = ".PP", usage = ".PP", doc = "Párrafo estándar en mom." },
    { name = ".LIST", usage = ".LIST [BULLET|DIGIT|ALPHA|ROMAN|DASH|OFF]", doc = "Inicia una lista o la cierra con .LIST OFF." },
    { name = ".ITEM", usage = ".ITEM", doc = "Nuevo elemento dentro de una lista .LIST." },
    { name = ".SHIFT_LIST", usage = ".SHIFT_LIST <medida>", doc = "Ajusta la sangría horizontal de la lista activa." },
    { name = ".QUOTE", usage = ".QUOTE [OFF]", doc = "Bloque de cita (o bloque contenedor junto con .CODE)." },
    { name = ".BLOCKQUOTE", usage = ".BLOCKQUOTE [OFF]", doc = "Cita en bloque con formato editorial." },
    { name = ".CODE", usage = ".CODE [OFF|BR|BREAK|SPREAD]", doc = "Activa fuente monoespaciada para bloques de código; cierra con .CODE OFF." },
    { name = ".CODE_SIZE", usage = ".CODE_SIZE <porcentaje>", doc = "Escala el tamaño de fuente dentro de bloques .CODE (ej. .CODE_SIZE 88)." },
    { name = ".EPIGRAPH", usage = ".EPIGRAPH [BLOCK] [OFF]", doc = "Epígrafe al comienzo del documento o sección." },
    { name = ".FOOTNOTE", usage = ".FOOTNOTE [OFF]", doc = "Nota al pie en mom; cierra con .FOOTNOTE OFF." },
    { name = ".ENDNOTE", usage = ".ENDNOTE [OFF]", doc = "Nota final en mom; cierra con .ENDNOTE OFF." },
    { name = ".TOC", usage = ".TOC", doc = "Genera la tabla de contenidos." },
    { name = ".AUTO_RELOCATE_TOC", usage = ".AUTO_RELOCATE_TOC [TOP|BEFORE_ENDNOTES]", doc = "Reubica automáticamente la tabla de contenidos al inicio en pdfmom." },
    { name = ".NEWPAGE", usage = ".NEWPAGE", doc = "Salto de página explícito." },
    { name = ".SP", usage = ".SP [n]", doc = "Inserta espacio vertical adicional." },
    { name = ".FAMILY", usage = ".FAMILY T|H|C|P|...", doc = "Cambia la familia tipográfica (Times, Helvetica, Courier, Palatino)." },
    { name = ".FT", usage = ".FT R|I|B|BI|CR", doc = "Cambia el estilo de fuente actual." },
    { name = ".PT_SIZE", usage = ".PT_SIZE <puntos>", doc = "Establece el tamaño de letra en puntos." },
    { name = ".LS", usage = ".LS <puntos>", doc = "Establece el interlineado (leading)." },
    { name = ".QUAD", usage = ".QUAD LEFT|RIGHT|CENTER|JUSTIFY", doc = "Alineación del texto." },
    { name = ".JUSTIFY", usage = ".JUSTIFY", doc = "Justifica el texto en ambos márgenes." },
    { name = ".LEFT", usage = ".LEFT", doc = "Alineación a la izquierda (sin justificar)." },
    { name = ".CENTER", usage = ".CENTER", doc = "Alineación centrada." },
    { name = ".RIGHT", usage = ".RIGHT", doc = "Alineación a la derecha." },
    { name = ".RULE", usage = ".RULE [peso]", doc = "Dibuja una línea horizontal del ancho del texto." },
    { name = ".PDF_LINK", usage = '.PDF_LINK <id> "<Texto>"', doc = "Enlace interno PDF hacia un marcador/HEADING." },
    { name = ".PDF_WWW_LINK", usage = '.PDF_WWW_LINK <url> "<Texto>"', doc = "Hipervínculo externo en el PDF." },
    { name = ".TS", usage = ".TS [H]\n<opciones>;\n<formato>.\n<datos>\n.TE", doc = "Inicio de tabla (preprocesador tbl)." },
    { name = ".TH", usage = ".TH", doc = "Marca el fin de la cabecera repetible dentro de .TS H." },
    { name = ".TE", usage = ".TE", doc = "Fin de tabla tbl." },
    { name = ".EQ", usage = ".EQ\n<ecuación>\n.EN", doc = "Inicio de ecuación (preprocesador eqn)." },
    { name = ".EN", usage = ".EN", doc = "Fin de ecuación eqn." },
    { name = ".PS", usage = ".PS\n<diagrama>\n.PE", doc = "Inicio de diagrama (preprocesador pic)." },
    { name = ".PE", usage = ".PE", doc = "Fin de diagrama pic." },
  },
  tbl = {
    { name = "allbox", usage = "allbox", doc = "Dibuja bordes alrededor de todas las celdas de la tabla." },
    { name = "box", usage = "box", doc = "Dibuja un recuadro exterior alrededor de la tabla." },
    { name = "doublebox", usage = "doublebox", doc = "Dibuja un doble recuadro exterior." },
    { name = "center", usage = "center", doc = "Centra horizontalmente la tabla en la página." },
    { name = "expand", usage = "expand", doc = "Expande la tabla para ocupar todo el ancho de línea." },
    { name = "tab", usage = "tab(|)", doc = "Define el carácter separador de columnas (ej. tab(|))." },
    { name = "nospaces", usage = "nospaces", doc = "Ignora espacios iniciales y finales en las celdas." },
    { name = "linesize", usage = "linesize(n)", doc = "Tamaño en puntos para las líneas de borde." },
    { name = "delim", usage = "delim(xy)", doc = "Delimitadores eqn embebidos dentro de celdas tbl." },
    { name = ".TH", usage = ".TH", doc = "Separa la cabecera repetible del cuerpo en tablas .TS H." },
    { name = ".TE", usage = ".TE", doc = "Cierra el bloque de tabla tbl." },
  },
  eqn = {
    { name = "delim", usage = "delim $$", doc = "Define delimitadores para ecuaciones en línea (ej. delim $$)." },
    { name = "define", usage = "define <nombre> '<body>'", doc = "Define una macro o abreviatura en eqn." },
    { name = "ndefine", usage = "ndefine <nombre> '<body>'", doc = "Define una macro eqn solo para salida nroff." },
    { name = "tdefine", usage = "tdefine <nombre> '<body>'", doc = "Define una macro eqn solo para salida troff." },
    { name = "gsize", usage = "gsize <n>", doc = "Tamaño global de fuente para ecuaciones." },
    { name = "gfont", usage = "gfont <F>", doc = "Fuente global para ecuaciones." },
    { name = "from", usage = "sum from i=1 to n ...", doc = "Límite inferior de operador (sum, int, prod)." },
    { name = "to", usage = "sum from i=1 to n ...", doc = "Límite superior de operador." },
    { name = "over", usage = "{ a } over { b }", doc = "Fracción horizontal." },
    { name = "sup", usage = "x sup 2", doc = "Superíndice." },
    { name = "sub", usage = "x sub i", doc = "Subíndice." },
    { name = "sqrt", usage = "sqrt { x }", doc = "Raíz cuadrada." },
    { name = "sum", usage = "sum", doc = "Símbolo de sumatorio." },
    { name = "int", usage = "int", doc = "Símbolo de integral." },
    { name = "prod", usage = "prod", doc = "Símbolo de productorio." },
    { name = "inf", usage = "inf", doc = "Símbolo de infinito." },
    { name = "partial", usage = "partial", doc = "Símbolo de derivada parcial." },
    { name = "left", usage = "left ( ... right )", doc = "Delimitador izquierdo autoajustable en altura." },
    { name = "right", usage = "left ( ... right )", doc = "Delimitador derecho autoajustable en altura." },
    { name = "matrix", usage = "matrix { ccol { a above b } ccol { c above d } }", doc = "Construye una matriz alineada." },
    { name = "pile", usage = "pile { a above b }", doc = "Apila elementos verticalmente centrados." },
    { name = ".EN", usage = ".EN", doc = "Cierra el bloque de ecuación eqn." },
  },
  pic = {
    { name = "box", usage = 'box "Texto" wid 1.2 ht 0.6', doc = "Dibuja un rectángulo en el diagrama pic." },
    { name = "circle", usage = 'circle "Texto" rad 0.4', doc = "Dibuja un círculo." },
    { name = "ellipse", usage = 'ellipse "Texto" wid 1.2 ht 0.6', doc = "Dibuja una elipse." },
    { name = "arc", usage = "arc cw from A to B", doc = "Dibuja un arco circular." },
    { name = "line", usage = "line from A to B", doc = "Dibuja un segmento o polilínea." },
    { name = "arrow", usage = "arrow right 0.8", doc = "Dibuja una flecha." },
    { name = "spline", usage = "spline from A then right 1 then down 1", doc = "Dibuja una curva spline suave." },
    { name = "move", usage = "move right 0.5", doc = "Desplaza la posición actual sin dibujar." },
    { name = "up", usage = "up [dist]", doc = "Dirección hacia arriba." },
    { name = "down", usage = "down [dist]", doc = "Dirección hacia abajo." },
    { name = "left", usage = "left [dist]", doc = "Dirección hacia la izquierda." },
    { name = "right", usage = "right [dist]", doc = "Dirección hacia la derecha." },
    { name = "wid", usage = "wid <n>", doc = "Atributo de anchura del objeto (en pulgadas por defecto)." },
    { name = "ht", usage = "ht <n>", doc = "Atributo de altura del objeto." },
    { name = "rad", usage = "rad <n>", doc = "Radio de círculo o arco." },
    { name = "diam", usage = "diam <n>", doc = "Diámetro de círculo." },
    { name = "at", usage = "at <pos>", doc = "Coloca el objeto en una coordenada o etiqueta." },
    { name = "with", usage = "with .nw at <pos>", doc = "Alinea una esquina/punto de anclaje del objeto." },
    { name = "from", usage = "from <pos>", doc = "Punto inicial de línea/flecha/arco." },
    { name = "to", usage = "to <pos>", doc = "Punto final de línea/flecha/arco." },
    { name = "then", usage = "then <dir> <dist>", doc = "Encadena otro segmento en líneas/flechas/splines." },
    { name = ".PE", usage = ".PE", doc = "Cierra el bloque de diagrama pic." },
  },
  roff = {
    { name = ".ds", usage = ".ds <nombre> <valor>", doc = "Define una cadena de texto accesible con \\*[nombre]." },
    { name = ".nr", usage = ".nr <nombre> <valor>", doc = "Define o modifica un registro numérico accesible con \\n[nombre]." },
    { name = ".de", usage = ".de <nombre>\n...\n..", doc = "Define una macro troff personalizada." },
    { name = ".if", usage = ".if <cond> <acción>", doc = "Condicional simple en troff." },
    { name = ".ie", usage = ".ie <cond> <acción>", doc = "Condicional if-else (emparejado con .el)." },
    { name = ".el", usage = ".el <acción>", doc = "Rama else para .ie." },
    { name = ".in", usage = ".in [+/-]<medida>", doc = "Ajusta la sangría izquierda." },
    { name = ".nf", usage = ".nf", doc = "Desactiva el relleno de líneas (modo literal / no-fill)." },
    { name = ".fi", usage = ".fi", doc = "Reactiva el relleno y ajuste normal de líneas." },
    { name = ".fam", usage = ".fam [T|H|C|P]", doc = "Cambia la familia tipográfica base (sin argumento restaura)." },
    { name = ".ft", usage = ".ft [R|I|B|BI|CR]", doc = "Cambia la fuente actual (sin argumento restaura la previa)." },
    { name = ".ps", usage = ".ps [+/-]<n>", doc = "Cambia el tamaño de punto de la fuente." },
    { name = ".vs", usage = ".vs [+/-]<n>", doc = "Cambia el espaciado vertical entre líneas." },
    { name = ".sp", usage = ".sp [n]", doc = "Inserta espacio vertical (líneas o medida)." },
    { name = ".br", usage = ".br", doc = "Fuerza un salto de línea sin iniciar nuevo párrafo." },
    { name = ".bp", usage = ".bp", doc = "Salto de página." },
    { name = ".so", usage = ".so <archivo>", doc = "Incluye otro archivo fuente groff." },
    { name = ".eo", usage = ".eo", doc = "Desactiva el carácter de escape (\\) temporalmente." },
    { name = ".ec", usage = ".ec [c]", doc = "Reactiva el carácter de escape (por defecto \\)." },
  },
}

---@param bufnr? integer
---@param lnum? integer 1-indexed line number
---@return string
function M.detect_context(bufnr, lnum)
  bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return "ms"
  end

  local row = lnum or vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, row, false)
  local active_filter = nil

  for i, line in ipairs(lines) do
    if active_filter then
      local end_pat = config.options.filters[active_filter] and config.options.filters[active_filter].end_pattern
      if end_pat and line:match(end_pat) and i < row then
        active_filter = nil
      end
    else
      for name, filter in pairs(config.options.filters) do
        if filter.start_pattern and line:match(filter.start_pattern) then
          if i < row then
            active_filter = name
          end
          break
        end
      end
    end
  end

  if active_filter and M.sets[active_filter] then
    return active_filter
  end

  return vim.b[bufnr].groff_macro or "ms"
end

---@param ctx string
---@return GroffMacroEntry[]
function M.for_context(ctx)
  local result = {}
  local seen = {}

  local function append_set(set_name)
    local entries = M.sets[set_name]
    if not entries then
      return
    end
    for _, entry in ipairs(entries) do
      if not seen[entry.name] then
        seen[entry.name] = true
        table.insert(result, {
          name = entry.name,
          usage = entry.usage,
          doc = entry.doc,
          category = set_name,
        })
      end
    end
  end

  append_set(ctx)
  if ctx == "ms" or ctx == "mom" then
    append_set("roff")
  end

  return result
end

---@param word? string
---@param bufnr? integer
---@param lnum? integer
---@return GroffMacroEntry?
function M.lookup(word, bufnr, lnum)
  if not word or word == "" then
    return nil
  end

  bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
  local ctx = M.detect_context(bufnr, lnum)

  local candidates = { word }
  if word:sub(1, 1) == "." then
    local body = word:sub(2)
    table.insert(candidates, "." .. body:upper())
    table.insert(candidates, "." .. body:lower())
    table.insert(candidates, body:lower())
  else
    table.insert(candidates, word:lower())
    table.insert(candidates, "." .. word)
    table.insert(candidates, "." .. word:upper())
    table.insert(candidates, "." .. word:lower())
  end

  local order = { ctx }
  if ctx ~= "roff" then
    table.insert(order, "roff")
  end
  for _, name in ipairs({ "ms", "mom", "tbl", "eqn", "pic" }) do
    if name ~= ctx then
      table.insert(order, name)
    end
  end

  for _, set_name in ipairs(order) do
    local entries = M.sets[set_name]
    if entries then
      for _, cand in ipairs(candidates) do
        for _, entry in ipairs(entries) do
          if entry.name == cand then
            return {
              name = entry.name,
              usage = entry.usage,
              doc = entry.doc,
              category = set_name,
            }
          end
        end
      end
    end
  end

  return nil
end

return M
