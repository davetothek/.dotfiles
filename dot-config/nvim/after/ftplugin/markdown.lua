-- SPDX-License-Identifier: MIT
-- gf on a file:// link opens the target in Neovim at its #L<line> or
-- #L<start>-<end> anchor. On a footnote reference ([^n]) gf follows the file:// link in the
-- footnote definition. Any other link of an ish answer, such as an https
-- link to a published tree, goes to utils.ish_link, if the ish pack is installed.
-- Elsewhere gf keeps its default behaviour.

-- Return the file:// URI under the cursor column on the line, or nil.
local function uri_at(line, col)
  local init = 1
  while true do
    local s, e = line:find('file://[^%s%)>%]]+', init)
    if not s then
      return nil
    end
    if col >= s and col <= e then
      return line:sub(s, e)
    end
    init = e + 1
  end
end

-- Return the first file:// URI in the definition of footnote `label`, or nil.
local function footnote_uri(buf, label)
  local prefix = '[^' .. label .. ']:'
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if vim.startswith(line, prefix) then
      return line:match('file://[^%s%)>%]]+')
    end
  end
end

-- Return the footnote label of the [^n] reference under the cursor, or nil.
local function footnote_at(line, col)
  local init = 1
  while true do
    local s, e, label = line:find('%[%^([^%]]+)%]', init)
    if not s then
      return nil
    end
    if col >= s and col <= e then
      return label
    end
    init = e + 1
  end
end

-- Open the real path and place the cursor with the API, so that no spurious
-- `file#L..` buffer exists for the BufNewFile autocommands, and the jumplist
-- holds one entry: the link. A #L<start>-<end> anchor selects the range.
local function open_uri(uri)
  local path, anchor = uri:sub(#'file://' + 1):match('^([^#]*)#?(.*)$')
  vim.cmd.edit(vim.fn.fnameescape(vim.uri_decode(path)))
  local first = tonumber(anchor:match('^L(%d+)'))
  if not first then
    return
  end
  local last = tonumber(anchor:match('^L%d+%-L?(%d+)'))
  local count = vim.api.nvim_buf_line_count(0)
  if last then
    vim.api.nvim_win_set_cursor(0, { math.min(last, count), 0 })
    vim.cmd('normal! V')
  end
  vim.api.nvim_win_set_cursor(0, { math.min(first, count), 0 })
  vim.cmd('normal! zz')
end

vim.keymap.set('n', 'gf', function()
  local line = vim.api.nvim_get_current_line()
  local col = vim.fn.col('.')
  local uri = uri_at(line, col)
  if not uri then
    local label = footnote_at(line, col)
    uri = label and footnote_uri(0, label)
  end
  if uri then
    open_uri(uri)
  else
    local ok, ish_link = pcall(require, 'utils.ish_link')
    if ok then
      ish_link.follow()
    else
      vim.api.nvim_feedkeys('gf', 'n', false)
    end
  end
end, { buffer = true, desc = 'Open a link, a footnote target, or a file' })

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and (vim.b.undo_ftplugin .. ' | ') or '')
  .. 'silent! nunmap <buffer> gf'
