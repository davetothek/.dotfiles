-- SPDX-License-Identifier: MIT
-- Global keymaps (non-LSP, non-plugin). Loaded after all plugin/ files via
-- after/plugin/keymaps.lua. Plugin-specific maps live in their plugin/*.lua
-- spec; LSP buffer-local maps in lua/core/lsp/keymaps.lua.
-- Window/pane navigation (<C-h/j/k/l>) lives in plugin/tmux.lua.

local map = vim.keymap.set

-- ---------------------------------------------------------------------
-- Editing
-- ---------------------------------------------------------------------
-- Paste from system clipboard.
map({ 'n', 'x' }, '<leader>P', '"+p', { desc = 'Paste from system clipboard' })

-- Move lines / selections
map('n', '<A-j>', ':m .+1<CR>==', { desc = 'Move line down' })
map('n', '<A-k>', ':m .-2<CR>==', { desc = 'Move line up' })
map('v', '<A-j>', ":m '>+1<CR>gv=gv", { desc = 'Move selection down' })
map('v', '<A-k>', ":m '<-2<CR>gv=gv", { desc = 'Move selection up' })
map('i', '<A-j>', '<Esc>:m .+1<CR>==gi', { desc = 'Move line down' })
map('i', '<A-k>', '<Esc>:m .-2<CR>==gi', { desc = 'Move line up' })

-- ---------------------------------------------------------------------
-- Yazi quick-edit: when nvim is launched as yazi's opener (yazi exports
-- YAZI_LEVEL/YAZI_ID into the child env), make `q` quit the window so the
-- file-manager round-trip stays one keystroke. On the last window this
-- exits nvim back to yazi; splits close one at a time. Trades away macro
-- recording, which is a fair deal for a transient editor session.
-- Buffer-local `q` maps (help, quickfix, neo-tree, …) still win.
-- ---------------------------------------------------------------------
if vim.env.YAZI_LEVEL then
  map('n', 'q', '<cmd>q<CR>', { desc = 'Quit window (yazi session)' })
end

-- ---------------------------------------------------------------------
-- Quickfix
-- ---------------------------------------------------------------------
local function toggle_qflist()
  if vim.fn.empty(vim.fn.getqflist()) == 1 then
    vim.notify('Quickfix list is empty', vim.log.levels.INFO)
    return
  end
  if vim.fn.getqflist({ winid = 0 }).winid > 0 then
    vim.cmd('cclose')
  else
    vim.cmd('copen')
  end
end

map('n', '<leader>q', toggle_qflist, { desc = 'Toggle quickfix list' })
map('n', ']q', function()
  if not pcall(vim.cmd, 'cnext') then
    vim.cmd('cfirst')
  end
end, { desc = 'Next quickfix item (wrap)' })
map('n', '[q', function()
  if not pcall(vim.cmd, 'cprev') then
    vim.cmd('clast')
  end
end, { desc = 'Previous quickfix item (wrap)' })

-- ---------------------------------------------------------------------
-- Find (fzf-lua via utils.picker)
-- ---------------------------------------------------------------------
local function pick(fn, opts)
  return function()
    require('utils.picker')[fn](opts)
  end
end

map('n', '<leader>ff', pick('files'), { desc = 'Files' })
map('n', '<leader>fg', pick('live_grep'), { desc = 'Live Grep' })
map('n', '<leader>fb', pick('buffers'), { desc = 'Buffers' })
map('n', '<leader>fh', pick('help_tags'), { desc = 'Help Tags' })
map('n', '<leader>fo', pick('oldfiles'), { desc = 'Old Files' })
map('n', '<leader>fw', pick('grep_cword'), { desc = 'Grep CWORD' })
map('v', '<leader>fw', pick('grep_visual'), { desc = 'Grep selection' })
map('n', '<leader>fj', pick('jumplist'), { desc = 'Jumplist' })
map('n', '<leader>fd', pick('diagnostics'), { desc = 'Diagnostics (buffer)' })
map('n', '<leader>fD', pick('diagnostics_workspace'), { desc = 'Diagnostics (workspace)' })
map('n', '<leader>fz', pick('zoxide'), { desc = 'Zoxide' })
map('n', '<leader>fr', pick('lsp_references'), { desc = 'References (LSP)' })
map('n', '<leader>fs', pick('lsp_document_symbols'), { desc = 'Symbols (document)' })
map('n', '<leader>fS', pick('lsp_workspace_symbols'), { desc = 'Symbols (workspace)' })
map('n', '<leader>fl', pick('current_buffer_lines'), { desc = 'Buffer lines' })
map('n', '<leader>fk', pick('keymaps'), { desc = 'Keymaps' })
map('n', '<leader>fc', pick('commands'), { desc = 'Commands' })
map('n', '<leader>fm', pick('marks'), { desc = 'Marks' })
map('n', '<leader><leader>', pick('resume'), { desc = 'Resume last picker' })

-- ---------------------------------------------------------------------
-- ish: <leader>i reads the index of this machine, <leader>ir the server.
-- `ish install` adds the pack. Without it these keys have no maps.
-- ---------------------------------------------------------------------
if #vim.api.nvim_get_runtime_file('lua/utils/ish.lua', false) > 0 then
  map('n', '<leader>fi', pick('ish'), { desc = 'Semantic search (ish)' })
  map('n', '<leader>fa', function()
    require('utils.ish_ask').ask()
  end, { desc = 'Ask ish a question' })

  local function ish_search(source, types)
    return function()
      local ish = require('utils.ish')
      if types then
        ish.search_type(types, { source = source })
      else
        ish.search({ source = source })
      end
    end
  end

  local function ish_ask(source)
    return function()
      require('utils.ish_ask').ask(nil, { source = source })
    end
  end

  for _, side in ipairs({
    { prefix = '<leader>i', source = 'local', name = '' },
    { prefix = '<leader>ir', source = 'remote', name = ' on the server' },
  }) do
    local p, s, n = side.prefix, side.source, side.name
    map('n', p .. 'i', ish_search(s), { desc = 'Search' .. n })
    map('n', p .. 'c', ish_search(s, { 'code' }), { desc = 'Search code' .. n })
    map('n', p .. 'd', ish_search(s, { 'doc' }), { desc = 'Search docs' .. n })
    map('n', p .. 't', ish_search(s, { 'test' }), { desc = 'Search tests' .. n })
    map('n', p .. 'a', ish_ask(s), { desc = 'Ask a question' .. n })
  end

  map('n', '<leader>ih', function()
    require('utils.ish').search_here({ source = 'local' })
  end, { desc = 'Search below this file' })
  map('n', '<leader>ix', function()
    require('utils.ish').index()
  end, { desc = 'Build or refresh the index' })
  map('n', '<leader>io', function()
    require('utils.ish_link').follow()
  end, { desc = 'Open the link under the cursor' })
end

-- ---------------------------------------------------------------------
-- UI / sessions
-- ---------------------------------------------------------------------
map('n', '<leader>s', pick('sessions'), { desc = 'Sessions' })
map('n', '<leader>h', function()
  local ok, starter = pcall(require, 'mini.starter')
  if ok then
    starter.open()
  end
end, { desc = 'Open start screen' })

-- ---------------------------------------------------------------------
-- Toggles (<leader>T) — LSP toggles (hints/format/completion) live in
-- core.lsp.keymaps; only editor-level toggles belong here.
-- ---------------------------------------------------------------------
map('n', '<leader>Tb', function()
  local ok, gitsigns = pcall(require, 'gitsigns')
  if ok then
    gitsigns.toggle_current_line_blame()
  else
    vim.notify('gitsigns not loaded', vim.log.levels.WARN)
  end
end, { desc = 'Toggle Git Blame' })
