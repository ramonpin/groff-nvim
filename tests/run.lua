local repo_root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local plugin_root = repo_root .. "/groff.nvim"
vim.opt.rtp:prepend(plugin_root)
vim.opt.rtp:append(plugin_root .. "/after")
vim.cmd("filetype plugin indent on")
dofile(plugin_root .. "/ftdetect/groff.lua")

local config = require("groff.config")
local diagnostics = require("groff.diagnostics")
local viewer = require("groff.viewer")
local compiler = require("groff.compiler")
local templates = require("groff.templates")
local macros = require("groff.macros")
local complete = require("groff.complete")
local help = require("groff.help")
local groff = require("groff")

local passed = 0
local failed = 0

local function assert_eq(actual, expected, label)
  if not vim.deep_equal(actual, expected) then
    error(
      string.format(
        "%s\n  expected: %s\n  actual:   %s",
        label or "assertion failed",
        vim.inspect(expected),
        vim.inspect(actual)
      ),
      2
    )
  end
end

local function assert_true(val, label)
  if not val then
    error(label or "expected truthy value", 2)
  end
end

local function run_test(name, fn)
  config.setup({})
  viewer.reset()
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    print("PASS: " .. name)
  else
    failed = failed + 1
    print("FAIL: " .. name .. "\n  " .. tostring(err))
  end
end

local function make_buf(name, lines, macro)
  local bufnr = vim.api.nvim_create_buf(false, true)
  if name and name ~= "" then
    vim.api.nvim_buf_set_name(bufnr, name)
  end
  if lines then
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  end
  if macro then
    vim.b[bufnr].groff_macro = macro
  end
  return bufnr
end

local function with_mocks(patch_fn, fn)
  local orig_system = vim.system
  local orig_kill = vim.uv.kill
  local orig_executable = vim.fn.executable
  local orig_notify = vim.notify

  local ok, err = pcall(function()
    patch_fn({
      system = orig_system,
      kill = orig_kill,
      executable = orig_executable,
      notify = orig_notify,
    })
    fn()
  end)

  vim.system = orig_system
  vim.uv.kill = orig_kill
  vim.fn.executable = orig_executable
  vim.notify = orig_notify

  if not ok then
    error(err, 2)
  end
end

local function write_file(path, lines)
  local fd = assert(io.open(path, "w"))
  fd:write(table.concat(lines, "\n") .. "\n")
  fd:close()
end

local function read_bytes(path)
  local fd = assert(io.open(path, "rb"))
  local data = fd:read("*a")
  fd:close()
  return data
end

-- 1. ftdetect tests
run_test("ftdetect assigns groff and groff_macro for .ms and .mom", function()
  local b_ms = make_buf("", {})
  local ft_ms = vim.filetype.match({ filename = "/tmp/sample.ms", buf = b_ms })
  assert_eq(ft_ms, "groff", ".ms filetype")
  assert_eq(vim.b[b_ms].groff_macro, "ms", ".ms groff_macro")

  local b_mom = make_buf("", {})
  local ft_mom = vim.filetype.match({ filename = "/tmp/sample.mom", buf = b_mom })
  assert_eq(ft_mom, "groff", ".mom filetype")
  assert_eq(vim.b[b_mom].groff_macro, "mom", ".mom groff_macro")

  vim.api.nvim_buf_delete(b_ms, { force = true })
  vim.api.nvim_buf_delete(b_mom, { force = true })
end)

-- 2. config tests
run_test("config.setup preserves defaults and applies overrides", function()
  config.setup({ viewer = "mupdf", encoding = "latin1" })
  assert_eq(config.options.viewer, "mupdf", "override viewer")
  assert_eq(config.options.encoding, "latin1", "override encoding")
  assert_eq(config.options.compile_on_save, true, "default compile_on_save")
  assert_eq(config.options.packages.mom.warning_args, { "-ww", "-Wreg", "-Wmac" }, "mom warning_args")
  assert_eq(config.options.filters.tbl.flag, "-t", "tbl flag")
end)

-- 3. filter detection tests
run_test("compiler.detect_filter_flags detects preprocessors accurately", function()
  local bufnr = make_buf("/tmp/filters.ms", {
    ".TL",
    ".TS H",
    "box.",
    ".TE",
    ".EQ I",
    "x = y",
    ".EN",
    ".PS 3",
    "box",
    ".PE",
    -- negative cases
    ".TSX",
    ".EQN",
    ".PS1",
  }, "ms")

  local flags = compiler.detect_filter_flags(bufnr)
  assert_eq(flags, { "-e", "-p", "-t" }, "all three flags sorted")

  local neg_buf = make_buf("/tmp/neg.ms", { ".TSX", ".EQN", ".PS1" }, "ms")
  assert_eq(compiler.detect_filter_flags(neg_buf), {}, "no false positives")

  config.setup({
    filters = {
      grap = { flag = "-G", start_pattern = "^%.G1%f[%s%z]", end_pattern = "^%.G2%f[%s%z]" },
    },
  })
  local custom_buf = make_buf("/tmp/grap.ms", { ".G1", "draw", ".G2" }, "ms")
  assert_eq(compiler.detect_filter_flags(custom_buf), { "-G" }, "custom filter flag")

  vim.api.nvim_buf_delete(bufnr, { force = true })
  vim.api.nvim_buf_delete(neg_buf, { force = true })
  vim.api.nvim_buf_delete(custom_buf, { force = true })
end)

-- 4. build_command tests
run_test("compiler.build_command constructs ms and mom commands", function()
  local b_ms = make_buf("/tmp/doc.ms", { ".TL", ".TS", ".TE" }, "ms")
  local cmd_ms = compiler.build_command(b_ms)
  assert_eq(cmd_ms, { "groff", "-ms", "-Tpdf", "-Kutf8", "-ww", "-t", "/tmp/doc.ms" }, "ms cmd")

  local b_mom = make_buf("/tmp/doc.mom", { ".START", ".EQ", ".EN" }, "mom")
  local cmd_mom = compiler.build_command(b_mom)
  assert_eq(cmd_mom, { "pdfmom", "-Kutf8", "-ww", "-Wreg", "-Wmac", "-e", "/tmp/doc.mom" }, "mom cmd")

  config.setup({ warnings = false })
  local cmd_nowarn = compiler.build_command(b_mom)
  assert_eq(cmd_nowarn, { "pdfmom", "-Kutf8", "-e", "/tmp/doc.mom" }, "warnings=false cmd")

  vim.api.nvim_buf_delete(b_ms, { force = true })
  vim.api.nvim_buf_delete(b_mom, { force = true })
end)

-- 5. diagnostics parser tests
run_test("diagnostics.parse handles troff warnings, preprocessors, paths, and dedup", function()
  local bufnr = make_buf("/tmp/project/doc.ms", { "line1", "line2", "line3", "line4", "line5" }, "ms")
  local stderr = table.concat({
    "troff:/tmp/project/doc.ms:4: warning: register 'undef' not defined",
    "troff:/tmp/project/doc.ms:4: warning: register 'undef' not defined",
    "tbl:/tmp/project/doc.ms:2: error: invalid column classifier 'x'",
    "eqn:doc.ms:3: error: syntax error",
    "pic:/tmp/project/doc.ms:5: fatal error: giving up",
    "troff:/usr/share/groff/1.23.0/tmac/om.tmac:99: warning: internal macro",
    "troff:/other/dir/doc.ms:1: warning: should be ignored",
    "doc.ms:1: warning: legacy format warning",
  }, "\n")

  local diags = diagnostics.parse(bufnr, stderr)
  assert_eq(#diags, 5, "deduped and filtered diagnostic count")

  assert_eq(diags[1].lnum, 3, "troff warning lnum")
  assert_eq(diags[1].severity, vim.diagnostic.severity.WARN, "troff warning severity")
  assert_eq(diags[1].message, "register 'undef' not defined", "troff warning message")

  assert_eq(diags[2].lnum, 1, "tbl error lnum")
  assert_eq(diags[2].severity, vim.diagnostic.severity.ERROR, "tbl error severity")
  assert_eq(diags[2].message, "[tbl] invalid column classifier 'x'", "tbl prefix")

  assert_eq(diags[3].lnum, 2, "eqn error lnum")
  assert_eq(diags[3].severity, vim.diagnostic.severity.ERROR, "eqn error severity")
  assert_eq(diags[3].message, "[eqn] syntax error", "eqn prefix")

  assert_eq(diags[4].lnum, 4, "pic fatal error lnum")
  assert_eq(diags[4].severity, vim.diagnostic.severity.ERROR, "pic fatal error severity")
  assert_eq(diags[4].message, "[pic] giving up", "pic prefix")

  assert_eq(diags[5].lnum, 0, "legacy lnum")
  assert_eq(diags[5].severity, vim.diagnostic.severity.WARN, "legacy severity")

  diagnostics.parse_and_set(bufnr, stderr)
  assert_eq(#vim.diagnostic.get(bufnr), 5, "vim.diagnostic.get count")
  diagnostics.clear(bufnr)
  assert_eq(#vim.diagnostic.get(bufnr), 0, "cleared diagnostics")

  vim.api.nvim_buf_delete(bufnr, { force = true })
end)

-- 6. templates tests
run_test("templates.insert replaces empty line, inserts below non-empty, supports custom", function()
  local bufnr = make_buf("/tmp/tpl.ms", { "" }, "ms")
  vim.api.nvim_set_current_buf(bufnr)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })

  assert_true(templates.insert("tbl"), "insert tbl on empty line")
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  assert_eq(lines[1], ".TS", "first line replaced")
  assert_eq(lines[#lines], ".TE", "last line of tbl")

  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { ".LP" })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  assert_true(templates.insert("eqn"), "insert eqn below non-empty line")
  lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  assert_eq(lines[1], ".LP", "original line kept")
  assert_eq(lines[2], ".EQ", "eqn inserted below")

  config.setup({ templates = { custom = { ".CUSTOM" } } })
  assert_true(vim.tbl_contains(templates.available(), "custom"), "custom template listed")
  assert_true(templates.insert("custom"), "insert custom template")

  vim.api.nvim_buf_delete(bufnr, { force = true })
end)

-- 7. init.setup tests (already-open buffer, no duplicate BufWritePost, commands)
run_test("groff.setup attaches to open groff buffers and avoids duplicate autocmds", function()
  local bufnr = make_buf("/tmp/open.ms", { ".TL", "Hi" }, nil)
  vim.bo[bufnr].filetype = "groff"

  groff.setup({ compile_on_save = true })
  assert_eq(vim.b[bufnr].groff_macro, "ms", "macro inferred from extension")

  local maps = vim.api.nvim_buf_get_keymap(bufnr, "n")
  local descs = {}
  for _, m in ipairs(maps) do
    if m.desc then
      descs[m.desc] = true
    end
  end
  assert_true(descs["Groff: Compile PDF"], "compile keymap present")
  assert_true(descs["Groff: View PDF"], "view keymap present")
  assert_true(descs["Groff: Insert tbl table"], "tbl keymap present")
  assert_true(descs["Groff: Select template to insert"], "select template keymap present")
  assert_true(descs["Groff: Show help & status"], "help keymap present")
  assert_true(descs["Groff: Macro documentation"], "hover doc keymap present")
  assert_eq(vim.bo[bufnr].omnifunc, "v:lua.require'groff.complete'.omnifunc", "omnifunc set")

  -- Trigger FileType again and ensure BufWritePost is not duplicated
  vim.api.nvim_exec_autocmds("FileType", { buffer = bufnr })
  local aus = vim.api.nvim_get_autocmds({ group = "GroffNvim", event = "BufWritePost", buffer = bufnr })
  assert_eq(#aus, 1, "single BufWritePost autocmd")

  local cmds = vim.api.nvim_get_commands({})
  assert_true(cmds.GroffCompile ~= nil, "GroffCompile exists")
  assert_true(cmds.GroffView ~= nil, "GroffView exists")
  assert_true(cmds.GroffInsert ~= nil, "GroffInsert exists")
  assert_true(cmds.GroffDoc ~= nil, "GroffDoc exists")
  assert_true(cmds.GroffHelp ~= nil, "GroffHelp exists")

  vim.api.nvim_buf_delete(bufnr, { force = true })
end)

-- 7b. macros, omnifunc, help, and vimdoc tests
run_test("macros.detect_context and lookup handle ms, mom, tbl, eqn, pic", function()
  local b_ms = make_buf("/tmp/ctx.ms", {
    ".TL",
    ".TS",
    "allbox;",
    ".TE",
    ".EQ",
    "x = 1",
    ".EN",
    ".PS",
    "box",
    ".PE",
    ".LP",
  }, "ms")

  assert_eq(macros.detect_context(b_ms, 1), "ms", "ms context")
  assert_eq(macros.detect_context(b_ms, 3), "tbl", "tbl context inside .TS/.TE")
  assert_eq(macros.detect_context(b_ms, 6), "eqn", "eqn context inside .EQ/.EN")
  assert_eq(macros.detect_context(b_ms, 9), "pic", "pic context inside .PS/.PE")
  assert_eq(macros.detect_context(b_ms, 11), "ms", "back to ms after .PE")

  local e1 = macros.lookup(".NH", b_ms, 1)
  assert_true(e1 ~= nil and e1.category == "ms", "lookup .NH in ms")
  local e2 = macros.lookup("nh", b_ms, 1)
  assert_true(e2 ~= nil and e2.name == ".NH", "lookup dotless case-insensitive nh -> .NH")
  local e3 = macros.lookup("allbox", b_ms, 3)
  assert_true(e3 ~= nil and e3.category == "tbl", "lookup allbox in tbl")

  local b_mom = make_buf("/tmp/ctx.mom", { ".START", ".HEADING 1 \"Test\"" }, "mom")
  local e4 = macros.lookup("heading", b_mom, 2)
  assert_true(e4 ~= nil and e4.name == ".HEADING" and e4.category == "mom", "lookup heading in mom")

  vim.api.nvim_buf_delete(b_ms, { force = true })
  vim.api.nvim_buf_delete(b_mom, { force = true })
end)

run_test("complete.omnifunc suggests context-aware macros and keywords", function()
  local b_ms = make_buf("/tmp/comp.ms", { ".N" }, "ms")
  vim.api.nvim_set_current_buf(b_ms)
  vim.api.nvim_win_set_cursor(0, { 1, 2 })
  assert_eq(complete.omnifunc(1, ""), 0, "findstart returns 0 for leading .N")
  local ms_items = complete.omnifunc(0, ".N")
  local ms_words = vim.tbl_map(function(i) return i.word end, ms_items)
  assert_true(vim.tbl_contains(ms_words, ".NH"), "omnifunc suggests .NH in ms")

  local b_tbl = make_buf("/tmp/comp_tbl.ms", { ".TS", "all" }, "ms")
  vim.api.nvim_set_current_buf(b_tbl)
  vim.api.nvim_win_set_cursor(0, { 2, 3 })
  assert_eq(complete.omnifunc(1, ""), 0, "findstart for tbl keyword")
  local tbl_items = complete.omnifunc(0, "all")
  assert_eq(tbl_items[1].word, "allbox", "omnifunc suggests allbox inside tbl")

  local b_pic = make_buf("/tmp/comp_pic.mom", { ".PS", "  arr" }, "mom")
  vim.api.nvim_set_current_buf(b_pic)
  vim.api.nvim_win_set_cursor(0, { 2, 5 })
  assert_eq(complete.omnifunc(1, ""), 2, "findstart respects indentation")
  local pic_items = complete.omnifunc(0, "arr")
  assert_eq(pic_items[1].word, "arrow", "omnifunc suggests arrow inside pic")

  vim.api.nvim_buf_delete(b_ms, { force = true })
  vim.api.nvim_buf_delete(b_tbl, { force = true })
  vim.api.nvim_buf_delete(b_pic, { force = true })
end)

run_test("help.hover_doc, help.show_help, and :help groff work", function()
  local bufnr = make_buf("/tmp/help.ms", { ".NH 1", "Intro" }, "ms")
  vim.api.nvim_set_current_buf(bufnr)
  vim.api.nvim_win_set_cursor(0, { 1, 1 })

  local ok_doc, entry = help.hover_doc()
  assert_true(ok_doc and entry and entry.name == ".NH", "hover_doc resolves .NH under cursor")
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      vim.api.nvim_win_close(win, true)
    end
  end

  local ok_miss = true
  with_mocks(function()
    vim.notify = function() end
  end, function()
    ok_miss = help.hover_doc("NONEXISTENT_MACRO_XYZ")
  end)
  assert_eq(ok_miss, false, "hover_doc returns false on unknown macro")

  local help_win = help.show_help(bufnr)
  assert_true(vim.api.nvim_win_is_valid(help_win), "show_help creates floating window")
  vim.api.nvim_win_close(help_win, true)

  assert_eq(vim.fn.filereadable(plugin_root .. "/doc/tags"), 1, "doc/tags generated")
  vim.cmd("help groff-nvim")
  assert_eq(vim.bo.filetype, "help", ":help groff-nvim opens vimdoc")
  vim.cmd("helpclose")

  vim.api.nvim_buf_delete(bufnr, { force = true })
end)

-- 8. after/syntax/groff.vim tests
run_test("after/syntax/groff.vim loads cleanly on groff filetype", function()
  local bufnr = make_buf("/tmp/syn.mom", {
    ".TITLE \"Hi\"",
    ".TS",
    "allbox;",
    "l.",
    "cell",
    ".TE",
  }, "mom")
  vim.api.nvim_set_current_buf(bufnr)
  vim.cmd("syntax on")
  vim.bo[bufnr].filetype = "groff"

  assert_eq(vim.b[bufnr].groff_embedded_syntax, 1, "embedded syntax loaded")
  local syn_out = vim.api.nvim_exec2("syntax list groffTblBlock groffEqnBlock groffPicBlock groffMomMacro", { output = true }).output
  assert_true(syn_out:find("groffTblBlock") ~= nil, "groffTblBlock defined")
  assert_true(syn_out:find("groffMomMacro") ~= nil, "groffMomMacro defined")

  vim.api.nvim_buf_delete(bufnr, { force = true })
end)

-- 8b. compiler failure / empty stdout guard tests
run_test("compiler.compile skips PDF write on nonzero exit or empty stdout", function()
  local fail_path = vim.fn.tempname()
  vim.fn.mkdir(fail_path, "p")
  local src = fail_path .. "/doc.ms"
  local pdf = fail_path .. "/doc.pdf"
  write_file(src, { ".TL", "Test" })

  local bufnr = vim.fn.bufadd(src)
  vim.fn.bufload(bufnr)
  vim.b[bufnr].groff_macro = "ms"

  local ok, err = pcall(function()
    with_mocks(function()
      vim.fn.executable = function()
        return 1
      end
      vim.notify = function() end
      vim.system = function(_, _, cb)
        cb({ code = 0, stdout = "", stderr = "" })
        return { pid = 1 }
      end
    end, function()
      local done = false
      local success = true
      compiler.compile(bufnr, {
        on_done = function(res_ok)
          success = res_ok
          done = true
        end,
      })
      assert_true(vim.wait(2000, function() return done end), "empty stdout callback timed out")
      assert_eq(success, false, "empty stdout returns false")
      assert_eq(vim.fn.filereadable(pdf), 0, "no PDF written on empty stdout")
    end)

    with_mocks(function()
      vim.fn.executable = function()
        return 1
      end
      vim.notify = function() end
      vim.system = function(_, _, cb)
        cb({ code = 2, stdout = "%PDF-1.4", stderr = "troff:" .. src .. ":1: fatal error: boom" })
        return { pid = 1 }
      end
    end, function()
      local done = false
      local success = true
      compiler.compile(bufnr, {
        on_done = function(res_ok)
          success = res_ok
          done = true
        end,
      })
      assert_true(vim.wait(2000, function() return done end), "nonzero exit callback timed out")
      assert_eq(success, false, "nonzero exit returns false")
      assert_eq(vim.fn.filereadable(pdf), 0, "no PDF written on nonzero exit")
      assert_eq(#vim.diagnostic.get(bufnr), 1, "fatal error diagnostic recorded")
    end)
  end)

  vim.api.nvim_buf_delete(bufnr, { force = true })
  vim.fn.delete(fail_path, "rf")
  if not ok then
    error(err, 0)
  end
end)

-- 9. viewer tests (mocked)
run_test("viewer manages sioyek reuse and mupdf SIGHUP without duplicates", function()
  local tmp_pdf = vim.fn.tempname() .. ".pdf"
  write_file(tmp_pdf, { "%PDF-1.4" })

  local ok, err = pcall(function()
    with_mocks(function()
      local calls = { system = {}, kills = {}, notifies = {} }
      _G.__test_calls = calls

      vim.fn.executable = function()
        return 1
      end
      vim.notify = function(msg, level)
        table.insert(calls.notifies, { msg = msg, level = level })
      end
      vim.system = function(cmd, opts)
        table.insert(calls.system, { cmd = cmd, opts = opts })
        return { pid = 424242 }
      end
      vim.uv.kill = function(pid, sig)
        table.insert(calls.kills, { pid = pid, sig = sig })
        return 0
      end
    end, function()
      local calls = _G.__test_calls
      config.setup({ viewer = "sioyek" })
      assert_true(viewer.open(tmp_pdf), "open sioyek")
      assert_eq(calls.system[1].cmd[1], "sioyek", "sioyek invoked")
      assert_eq(calls.system[1].cmd[2], "--reuse-window", "sioyek --reuse-window")

      config.setup({ viewer = "mupdf" })
      assert_true(viewer.open(tmp_pdf), "open mupdf first time")
      assert_eq(calls.system[2].cmd[1], "mupdf", "mupdf spawned")
      assert_true(viewer.open(tmp_pdf), "open mupdf second time sends SIGHUP")
      assert_eq(#calls.system, 2, "mupdf not spawned twice")
      assert_eq(calls.kills[#calls.kills], { pid = 424242, sig = "sighup" }, "SIGHUP sent on reopen")

      viewer.refresh(tmp_pdf)
      assert_eq(calls.kills[#calls.kills], { pid = 424242, sig = "sighup" }, "SIGHUP sent on refresh")
      _G.__test_calls = nil
    end)
  end)

  os.remove(tmp_pdf)
  if not ok then
    error(err, 0)
  end
end)

-- 10. Real integration tests with GNU groff & pdfmom
local tmpdir = vim.fn.tempname()
vim.fn.mkdir(tmpdir, "p")

local function cleanup_tmpdir()
  vim.fn.delete(tmpdir, "rf")
end

local ok_int, int_err = pcall(function()
  run_test("integration: compile .ms with tbl (.TS H), eqn, pic via groff", function()
    local ms_path = tmpdir .. "/valid.ms"
    local pdf_path = tmpdir .. "/valid.pdf"
    write_file(ms_path, {
      ".TL",
      "Integration Test",
      ".LP",
      "Sample text.",
      ".TS H",
      "allbox tab(|);",
      "c c.",
      "Col1|Col2",
      ".TH",
      "A|B",
      ".TE",
      ".EQ",
      "x = y + 1",
      ".EN",
      ".PS",
      'box "OK"',
      ".PE",
    })

    local bufnr = vim.fn.bufadd(ms_path)
    vim.fn.bufload(bufnr)
    vim.b[bufnr].groff_macro = "ms"

    local done = false
    local success = false
    compiler.compile(bufnr, {
      on_done = function(ok)
        success = ok
        done = true
      end,
    })

    assert_true(vim.wait(10000, function() return done end), "groff compile timed out")
    assert_true(success, "groff compile succeeded")
    assert_eq(vim.fn.filereadable(pdf_path), 1, "PDF exists")
    assert_eq(read_bytes(pdf_path):sub(1, 5), "%PDF-", "PDF magic bytes")
    assert_eq(#vim.diagnostic.get(bufnr), 0, "no diagnostics on valid .ms")

    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)

  run_test("integration: .ms errors and warnings map to exact diagnostic lines", function()
    local ms_path = tmpdir .. "/broken.ms"
    write_file(ms_path, {
      ".TL",
      "Broken",
      ".LP",
      "Undefined \\n[no_such_reg]",
      ".TS",
      "badopt;",
      "x.",
      "a",
      ".TE",
    })

    local bufnr = vim.fn.bufadd(ms_path)
    vim.fn.bufload(bufnr)
    vim.b[bufnr].groff_macro = "ms"

    local done = false
    compiler.compile(bufnr, {
      on_done = function()
        done = true
      end,
    })

    assert_true(vim.wait(10000, function() return done end), "groff error compile timed out")
    local diags = vim.diagnostic.get(bufnr)
    assert_true(#diags >= 2, "expected at least warning + tbl error diagnostics")

    local saw_warn = false
    local saw_tbl_err = false
    for _, d in ipairs(diags) do
      if d.severity == vim.diagnostic.severity.WARN and d.lnum == 3 then
        saw_warn = true
      end
      if d.severity == vim.diagnostic.severity.ERROR and d.message:match("^%[tbl%]") and d.lnum == 5 then
        saw_tbl_err = true
      end
    end
    assert_true(saw_warn, "expected WARN on line 4 (0-indexed 3)")
    assert_true(saw_tbl_err, "expected [tbl] ERROR on line 6 (0-indexed 5)")

    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)

  run_test("integration: compile .mom with tbl, eqn, pic via pdfmom with zero om.tmac noise", function()
    local mom_path = tmpdir .. "/valid.mom"
    local pdf_path = tmpdir .. "/valid.pdf"
    write_file(mom_path, {
      '.TITLE "Mom Integration"',
      '.AUTHOR "Tester"',
      ".DOCTYPE DEFAULT",
      ".PRINTSTYLE TYPESET",
      ".PAPER A4",
      ".START",
      ".PP",
      "Hello mom.",
      ".TS",
      "allbox tab(|);",
      "l r.",
      "Key|Val",
      ".TE",
      ".EQ",
      "a + b = c",
      ".EN",
      ".PS",
      'box "Mom"',
      ".PE",
    })

    local bufnr = vim.fn.bufadd(mom_path)
    vim.fn.bufload(bufnr)
    vim.b[bufnr].groff_macro = "mom"

    local done = false
    local success = false
    compiler.compile(bufnr, {
      on_done = function(ok)
        success = ok
        done = true
      end,
    })

    assert_true(vim.wait(15000, function() return done end), "pdfmom compile timed out")
    assert_true(success, "pdfmom compile succeeded")
    assert_eq(vim.fn.filereadable(pdf_path), 1, "mom PDF exists")
    assert_eq(read_bytes(pdf_path):sub(1, 5), "%PDF-", "mom PDF magic bytes")
    assert_eq(#vim.diagnostic.get(bufnr), 0, "no false-positive om.tmac diagnostics")

    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)

  run_test("integration: broken .mom reports tbl diagnostics on exact lines", function()
    local mom_path = tmpdir .. "/broken.mom"
    write_file(mom_path, {
      '.TITLE "Broken Mom"',
      ".DOCTYPE DEFAULT",
      ".PRINTSTYLE TYPESET",
      ".START",
      ".PP",
      "Text",
      ".TS",
      "badopt;",
      "x.",
      "a",
      ".TE",
    })

    local bufnr = vim.fn.bufadd(mom_path)
    vim.fn.bufload(bufnr)
    vim.b[bufnr].groff_macro = "mom"

    local done = false
    compiler.compile(bufnr, {
      on_done = function()
        done = true
      end,
    })

    assert_true(vim.wait(15000, function() return done end), "pdfmom broken compile timed out")

    local diags = vim.diagnostic.get(bufnr)
    local saw_tbl = false
    for _, d in ipairs(diags) do
      if d.severity == vim.diagnostic.severity.ERROR and d.message:match("^%[tbl%]") and d.lnum == 7 then
        saw_tbl = true
      end
    end
    assert_true(saw_tbl, "expected [tbl] error diagnostic on line 8 (0-indexed 7)")

    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)

  run_test("integration: examples/guia_groff_nvim.ms and .mom compile cleanly", function()
    local cases = {
      { file = "guia_groff_nvim.ms", macro = "ms" },
      { file = "guia_groff_nvim.mom", macro = "mom" },
    }

    for _, item in ipairs(cases) do
      local src = repo_root .. "/examples/" .. item.file
      local dst = tmpdir .. "/" .. item.file
      local pdf = tmpdir .. "/" .. item.file:gsub("%.%a+$", ".pdf")
      assert_eq(vim.fn.filereadable(src), 1, "example exists: " .. item.file)

      local data = read_bytes(src)
      local fd = assert(io.open(dst, "wb"))
      fd:write(data)
      fd:close()

      local bufnr = vim.fn.bufadd(dst)
      vim.fn.bufload(bufnr)
      vim.b[bufnr].groff_macro = item.macro

      assert_eq(compiler.detect_filter_flags(bufnr), { "-e", "-p", "-t" }, item.file .. " detects -e -p -t")

      local done = false
      local success = false
      compiler.compile(bufnr, {
        on_done = function(ok)
          success = ok
          done = true
        end,
      })

      assert_true(vim.wait(15000, function() return done end), item.file .. " compile timed out")
      assert_true(success, item.file .. " compile succeeded")
      assert_eq(vim.fn.filereadable(pdf), 1, item.file .. " PDF created")
      local pdf_bytes = read_bytes(pdf)
      assert_true(#pdf_bytes > 1000, item.file .. " PDF non-trivial size")
      assert_eq(pdf_bytes:sub(1, 5), "%PDF-", item.file .. " PDF magic bytes")
      assert_eq(#vim.diagnostic.get(bufnr), 0, item.file .. " zero diagnostics")

      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end)
end)

cleanup_tmpdir()

if not ok_int then
  failed = failed + 1
  print("FAIL: integration block error: " .. tostring(int_err))
end

print(string.format("\nSummary: %d passed, %d failed", passed, failed))
if failed > 0 then
  os.exit(1)
end
os.exit(0)
