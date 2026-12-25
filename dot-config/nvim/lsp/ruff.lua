-- lsp/ruff.lua
-- SPDX-License-Identifier: MIT

return {
  init_options = {
    settings = {
      configurationPreference = 'filesystemFirst',
      lineLength = 88,
      fixAll = true,
      organizeImports = true,
      showSyntaxErrors = true,
      codeAction = {
        disableRuleComment = {
          enable = true,
        },
      },
      lint = {
        enable = true,
      },
    },
  },
}
