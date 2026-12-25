-- lsp/tinymist.lua
-- SPDX-License-Identifier: MIT
-- Tinymist: Language server for Typst
-- https://github.com/Myriad-Dreamin/tinymist

return {
  cmd = { 'tinymist' },
  filetypes = { 'typst' },
  root_markers = { 'typst.toml', '.git' },
  settings = {
    exportPdf = 'onSave',
    formatterMode = 'typstyle',
    semanticTokens = 'disable',
  },
}
