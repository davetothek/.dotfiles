-- SPDX-License-Identifier: MIT
-- neotest consumer: the live output of a run in a bottom split (loaded by
-- `plugin/neotest.lua`).
--
-- The neotest output panel reads the output file of a position when its
-- results arrive, so it shows a run only after the run. The process of the
-- integrated strategy gives `output_stream()`, an async reader of the output
-- while the process runs. For a run of an adapter in `auto_live` this consumer
-- pumps that stream into a terminal buffer of its own and shows the buffer in
-- a bottom split, the same place as the output panel. `toggle` is bound to
-- `<leader>to`; without a live buffer it falls back to the output panel.

local nio = require('nio')
local lib = require('neotest.lib')

local M = { buf = nil, win = nil }

local auto_live = { ['neotest-macpyver'] = true }

-- The same geometry as the output panel.
local open_cmd = 'botright split | resize 15'

-- The run listener fires before the process starts, so the stream waits for
-- the process of the position.
local poll_ms, tries = 200, 50

local function win_valid()
  return M.win ~= nil and vim.api.nvim_win_is_valid(M.win)
end

local function buf_valid()
  return M.buf ~= nil and vim.api.nvim_buf_is_valid(M.buf)
end

--- Show the live buffer in the bottom split. False without a live buffer.
function M.open()
  if not buf_valid() then
    return false
  end
  if win_valid() then
    vim.api.nvim_win_set_buf(M.win, M.buf)
    return true
  end
  local current = vim.api.nvim_get_current_win()
  vim.cmd(open_cmd)
  M.win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(M.win, M.buf)
  vim.wo[M.win].number = false
  vim.wo[M.win].relativenumber = false
  vim.wo[M.win].signcolumn = 'no'
  vim.api.nvim_set_current_win(current)
  return true
end

function M.close()
  if win_valid() then
    vim.api.nvim_win_close(M.win, true)
  end
  M.win = nil
end

function M.toggle()
  if win_valid() then
    M.close()
  elseif not M.open() then
    require('neotest').output_panel.toggle()
  end
end

-- Replace the live buffer with a new terminal buffer and show it.
local function show_new_buffer(buf)
  local old = M.buf
  M.buf = buf
  M.open()
  if old and old ~= buf and vim.api.nvim_buf_is_valid(old) then
    pcall(vim.api.nvim_buf_delete, old, { force = true })
  end
end

-- Keep the live window on the last line, so it scrolls with the output. A
-- terminal window scrolls by itself only while it has the focus. The window
-- does not follow while it has the focus, so that the user can scroll back.
local function follow()
  if not win_valid() or not buf_valid() or vim.api.nvim_get_current_win() == M.win then
    return
  end
  if vim.api.nvim_win_get_buf(M.win) ~= M.buf then
    return
  end
  vim.api.nvim_win_set_cursor(M.win, { vim.api.nvim_buf_line_count(M.buf), 0 })
end

---@param client neotest.Client
return function(client)
  client.listeners.run = function(adapter_id, root_id)
    local name = adapter_id:match('^(.-):') or adapter_id
    if not auto_live[name] then
      return
    end
    nio.run(function()
      local tree = client:get_position(root_id, { adapter = adapter_id })
      if not tree then
        return
      end
      local instance
      for _ = 1, tries do
        local key = client._runner:get_process_key(tree, adapter_id)
        instance = key and client._runner._processes._instances[key]
        if instance then
          break
        end
        nio.sleep(poll_ms)
      end
      if not instance or not instance.output_stream then
        return
      end
      local buf = nio.api.nvim_create_buf(false, true)
      local chan = lib.ui.open_term(buf)
      vim.schedule(function()
        show_new_buffer(buf)
      end)
      local read = instance.output_stream()
      while true do
        local chunk = read()
        if not chunk then
          break
        end
        pcall(nio.api.nvim_chan_send, chan, chunk)
        vim.schedule(follow)
      end
    end)
  end
  return M
end
