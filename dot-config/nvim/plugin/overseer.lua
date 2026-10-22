-- SPDX-License-Identifier: MIT
-- overseer.nvim: task runner and job management (keymap-triggered, <leader>r*).

require('utils.lazy').add({
  src = 'https://github.com/stevearc/overseer.nvim',
  config = function()
    require('overseer').setup({})
  end,
  keys = {
    {
      '<leader>rr',
      function()
        require('utils.overseer').run()
      end,
      desc = 'Overseer: Run task (frecency)',
    },
    { '<leader>rt', '<cmd>OverseerToggle<cr>', desc = 'Overseer: Toggle task list' },
    { '<leader>ra', '<cmd>OverseerTaskAction<cr>', desc = 'Overseer: Task action' },
    {
      '<leader>rl',
      function()
        require('utils.overseer').rerun_last()
      end,
      desc = 'Overseer: Rerun last task',
    },
  },
})
