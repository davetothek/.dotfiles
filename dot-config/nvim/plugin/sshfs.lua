-- SPDX-License-Identifier: MIT
-- sshfs.nvim: remote filesystem. Loaded on the entry commands (:SSHConnect /
-- :SSHConfig); the first one you type registers the full set of SSH* commands.
-- (Other SSH* commands only operate on an active connection, so stubbing the
-- two entry points is sufficient.)

-- The remote folder of each host, as a JSON object of host to path. The file is
-- outside the dotfiles, so the host names stay out of this public repo.
local function host_paths()
  local ok, lines = pcall(vim.fn.readfile, vim.fn.stdpath('data') .. '/sshfs-host-paths.json')
  if not ok then
    return {}
  end
  return vim.json.decode(table.concat(lines, '\n'))
end

require('utils.lazy').add({
  src = 'https://github.com/uhs-robert/sshfs.nvim',
  cmd = { 'SSHConnect', 'SSHConfig' },
  config = function()
    require('sshfs').setup({
      host_paths = host_paths(),
    })
  end,
})
