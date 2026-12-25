-- SPDX-License-Identifier: MIT
-- neotest: test runner (Python, GTest, MacPyver YAML). Keymap-triggered (<leader>t*).

-- The folder names to skip on this machine, one per line. The file is outside
-- the dotfiles, so the folder names of work projects stay out of this public repo.
local function local_excludes()
  local ok, lines = pcall(vim.fn.readfile, vim.fn.stdpath('data') .. '/neotest-exclude')
  if not ok then
    return {}
  end
  return vim.tbl_filter(function(line)
    return line:match('%S') and not line:match('^%s*#')
  end, lines)
end
local excludes = local_excludes()

require('utils.lazy').add({
  src = 'https://github.com/nvim-neotest/neotest',
  deps = {
    'https://github.com/nvim-lua/plenary.nvim',
    'https://github.com/nvim-neotest/nvim-nio',
    'https://github.com/nvim-neotest/neotest-python',
    'https://github.com/alfaix/neotest-gtest',
  },
  config = function()
    require('neotest').setup({
      discovery = {
        filter_dir = function(name)
          if name:match('^%d%d%-%d%d%-%d%d_') then
            return false
          end
          if vim.tbl_contains(excludes, name) then
            return false
          end
          return not ({
            ['.git'] = true,
            ['.venv'] = true,
            ['.venv.devcontainer'] = true,
            ['bazel-bin'] = true,
            ['bazel-out'] = true,
            ['bazel-testlogs'] = true,
            ['bazel-Project'] = true,
            node_modules = true,
            __pycache__ = true,
          })[name]
        end,
      },
      adapters = {
        -- MacPyver YAML specifications, through the MacPyver pytest plugin.
        require('plugins.neotest.macpyver'),
        (function()
          local ok, gtest = pcall(require, 'neotest-gtest')
          if ok then
            -- setup() replaces the default matcher, so keep a reference to it.
            local is_test_file = require('neotest-gtest.config').is_test_file
            return gtest.setup({
              is_test_file = function(p)
                return not p:find('/build/', 1, true) and is_test_file(p)
              end,
            })
          end
        end)(),
        require('neotest-python')({
          -- Interpreter: rely on the active environment (sourced venv / mise /
          -- direnv). neotest-python auto-detects the interpreter when `python`
          -- is omitted, so we don't hardcode a path here.
          pytest_discover_instances = true,
          args = { '-s', '-v', '-p', 'no:macpyver', '-p', 'no:macpyver_native' },
          is_test_file = function(p)
            if p:find('/build/') then
              return false
            end
            for _, dir in ipairs(excludes) do
              if p:find('/' .. dir .. '/', 1, true) then
                return false
              end
            end
            return p:match('/test_.*%.py$') or p:sub(-8) == '_test.py' or p:sub(-7) == 'test_.py'
          end,
        }),
      },
      consumers = {
        -- Live output of a MacPyver run in the bottom split (<leader>to).
        live = require('plugins.neotest.live'),
      },
      status = { virtual_text = false, signs = true },
      output = { open_on_run = true },
      output_panel = { open = 'botright split | resize 15' },
      icons = { passed = '✓', failed = '✗', running = '●', skipped = '○' },
      strategies = {
        integrated = { width = 180, height = 40 },
      },
    })

    -- Auto-watch test files
    require('plugins.neotest.auto')
  end,
  keys = {
    {
      '<leader>ts',
      function()
        require('neotest').summary.toggle()
      end,
      desc = 'Neotest: Toggle summary',
    },
    {
      '<leader>tr',
      function()
        require('neotest').run.run()
      end,
      desc = 'Neotest: Run nearest',
    },
    {
      '<leader>tf',
      function()
        require('neotest').run.run(vim.fn.expand('%'))
      end,
      desc = 'Neotest: Run file',
    },
    {
      '<leader>ta',
      function()
        require('neotest').run.run(vim.uv.cwd())
      end,
      desc = 'Neotest: Run all (cwd)',
    },
    {
      '<leader>tn',
      function()
        require('neotest').jump.next({ status = 'failed' })
      end,
      desc = 'Neotest: Next failed',
    },
    {
      '<leader>tp',
      function()
        require('neotest').jump.prev({ status = 'failed' })
      end,
      desc = 'Neotest: Prev failed',
    },
    {
      '<leader>tm',
      function()
        require('neotest').summary.run_marked()
      end,
      desc = 'Neotest: Run marked',
    },
    {
      '<leader>to',
      function()
        require('neotest').live.toggle()
      end,
      desc = 'Neotest: Toggle output (live for MacPyver, else panel)',
    },
    {
      '<leader>tA',
      function()
        require('neotest').run.attach()
      end,
      desc = 'Neotest: Attach to nearest run (live output)',
    },
  },
})
