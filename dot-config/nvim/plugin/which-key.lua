-- SPDX-License-Identifier: MIT
-- which-key.nvim: keymap discovery (eager, so groups/stubs are discoverable).

require('utils.lazy').add({
  src = 'https://github.com/folke/which-key.nvim',
  lazy = false,
  init = function()
    vim.o.timeout = true
    vim.o.timeoutlen = 400
  end,
  config = function()
    local wk = require('which-key')

    wk.setup({ preset = 'helix' })

    wk.add({
      { '<leader>c', group = 'code' },
      { '<leader>d', group = 'debug' },
      { '<leader>e', group = 'explorer' },
      { '<leader>f', group = 'find' },
      { '<leader>g', group = 'git' },
      { '<leader>i', group = 'ish (this machine)' },
      { '<leader>ir', group = 'ish (server)' },
      { '<leader>n', group = 'notes' },
      { '<leader>o', group = 'org' },
      { '<leader>a', group = 'ai' },
      { '<leader>p', group = 'pi' },
      { '<leader>r', group = 'run' },
      { '<leader>t', group = 'tests' },
      { '<leader>T', group = 'toggles' },
      { '<leader>w', group = 'worktree' },
      { ']', group = 'next ->' },
      { '[', group = 'prev <-' },
      { 'g', group = 'goto' },
      { 'z', group = 'folds/scroll' },
    }, { mode = { 'n', 'v', 'o' } })

    wk.add({
      { 'gd', group = 'goto' },
    }, { mode = { 'n' } })
  end,
})
