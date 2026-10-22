-- lsp/ty.lua
-- SPDX-License-Identifier: MIT
return {
  -- ty does not read $VIRTUAL_ENV either. Give it the project venv, so that
  -- its import resolution and diagnostics use the installed packages.
  before_init = function(_, config)
    local venv = require('utils.venv').find(config.root_dir)
    if venv then
      config.settings.ty.configuration = vim.tbl_deep_extend(
        'force',
        config.settings.ty.configuration or {},
        { environment = { python = venv } }
      )
    end
  end,
  -- root_markers ={ 'ty.toml', 'pyproject.toml', 'setup.py', 'setup.cfg', 'requirements.txt', '.git' },
  settings = {
    ty = {
      diagnosticMode = 'workspace',
      -- configuration = {
      --     environment = {
      --         extra_paths = { "./src" },
      --     },
      -- },
      completions = {
        autoImport = true,
      },
    },
  },
}
