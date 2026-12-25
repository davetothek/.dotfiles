-- SPDX-License-Identifier: MIT
-- tabby.nvim: tabline that labels each tab with its tab-local cwd (:tcd),
-- plus scope.nvim, which scopes the buffer list to the tab (vim.schedule).
--
-- The tabline lists tabs only, no windows, so the neo-tree sidebar never
-- shows in it. A name set with `:Tabby rename_tab` wins over the cwd label.
-- 'showtabline' stays at its default (1): the line shows only with 2+ tabs.

-- Diffview opens its own tab and keeps the cwd, so the tab gets a prefix
-- from the filetype of its panel window.
local diffview_prefix = {
  DiffviewFiles = 'diff:',
  DiffviewFileHistory = 'history:',
}

-- Label for a tab without a custom name: the basename of its cwd, with a
-- prefix on a diffview tab.
local function cwd_label(tabid)
  local tabnr = vim.api.nvim_tabpage_get_number(tabid)
  local label = vim.fn.fnamemodify(vim.fn.getcwd(-1, tabnr), ':t')
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tabid)) do
    local prefix = diffview_prefix[vim.bo[vim.api.nvim_win_get_buf(win)].filetype]
    if prefix then return prefix .. label end
  end
  return label
end

require('utils.lazy').add({
  src = 'https://github.com/nanozuki/tabby.nvim',
  deps = { 'https://github.com/tiagovla/scope.nvim' },
  config = function()
    require('scope').setup({})
    require('tabby').setup({
      line = function(line)
        return {
          line.tabs().foreach(function(tab)
            local hl = tab.is_current() and 'TabLineSel' or 'TabLine'
            return {
              ' ',
              tab.number(),
              tab.name(),
              ' ',
              hl = hl,
              margin = ' ',
            }
          end),
          line.spacer(),
          hl = 'TabLineFill',
        }
      end,
      option = {
        tab_name = { name_fallback = cwd_label },
      },
    })
  end,
})
