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
