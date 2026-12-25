-- SPDX-License-Identifier: MIT
local neotest = require('neotest')

-- A watched file runs again on every save. A MacPyver specification can
-- drive a test bench, so it only gets the summary, never a watch.
local no_watch = { ['neotest-macpyver'] = true }

vim.api.nvim_create_autocmd('BufReadPost', {
  pattern = { '*.yml', '*.yaml' },
  callback = function(ev)
    local path = vim.fn.fnamemodify(ev.match, ':p')
    -- The configured adapters; the state consumer has no adapter list.
    for _, ad in ipairs(require('neotest.config').adapters or {}) do
      if ad and ad.is_test_file and ad.is_test_file(path) then
        if not no_watch[ad.name] then
          neotest.watch.watch(path)
        end
        neotest.summary.open()
        break
      end
    end
  end,
})
