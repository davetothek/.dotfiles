-- SPDX-License-Identifier: MIT
-- basedpyright: navigation + refactoring (hover, go-to-def, references, file
-- rename / import updates) only.  Diagnostics fully disabled — ruff + ty own
-- linting and type-checking.
--
-- `analysis.ignore = { "**" }` suppresses ALL diagnostics for every file while
-- leaving language features intact.  This is more robust than per-rule
-- severity overrides, which miss general/lint rules that survive
-- typeCheckingMode = "off" (reportUnusedFunction, reportMissingTypeArgument, …).

-- Excludes for this machine only, one glob per line. The file is outside the
-- dotfiles, so the folder names of work projects stay out of this public repo.
local function local_excludes()
  local ok, lines = pcall(vim.fn.readfile, vim.fn.stdpath('data') .. '/basedpyright-exclude')
  if not ok then
    return {}
  end
  return vim.tbl_filter(function(line)
    return line:match('%S') and not line:match('^%s*#')
  end, lines)
end

return {
  single_file_support = true,
  -- basedpyright takes its import search paths from python.pythonPath. Without
  -- it, the first `python` on PATH is used, which is not the project venv.
  before_init = function(_, config)
    local venv = require('utils.venv').find(config.root_dir)
    if venv then
      config.settings.python = vim.tbl_extend(
        'force',
        config.settings.python or {},
        { pythonPath = venv .. '/bin/python' }
      )
    end
    local analysis = config.settings.basedpyright.analysis
    analysis.exclude = vim.list_extend(vim.deepcopy(analysis.exclude), local_excludes())
  end,
  settings = {
    basedpyright = {
      analysis = {
        autoSearchPaths = true,
        useLibraryCodeForTypes = true,
        typeCheckingMode = 'off',
        ignore = { '**' },
        -- `exclude` stops the workspace walk only. Imports into these trees
        -- still resolve, so go-to-definition reaches them. A custom list
        -- replaces the pyright defaults, so the first three entries keep them.
        -- The bazel entries skip the symlinks into the output base, which hold
        -- hundreds of thousands of files. before_init adds the heavy project
        -- trees from local_excludes().
        exclude = {
          '**/node_modules',
          '**/__pycache__',
          '**/.*',
          '**/bazel-*',
          'external',
          'graphify-out',
        },
      },
    },
  },
}
