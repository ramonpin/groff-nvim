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
