-- lua/utils/venv.lua
-- SPDX-License-Identifier: MIT
-- Find the Python virtualenv of a project, for the Python language servers.
--
-- basedpyright and ty do not read $VIRTUAL_ENV. Without an explicit
-- interpreter they use the first `python` on PATH, and the mise hook puts the
-- mise Python ahead of the venv there. The search walks up from the server
-- root, so each git worktree and each nested project gets the venv of its own
-- checkout. The names and their order match zshrc.d/40-venv.zsh: in a
-- container `.venv.devcontainer` comes before `.venv`.

local M = {}

local in_container = vim.uv.fs_stat('/.dockerenv') ~= nil
local names = in_container and { '.venv.devcontainer', '.venv' } or { '.venv' }

---@param venv string
---@return boolean
local function has_python(venv)
  return vim.fn.executable(venv .. '/bin/python') == 1
end

--- The nearest venv at or above `start`. Falls back to $VIRTUAL_ENV.
---@param start string|nil directory to search from, usually the server root
---@return string|nil venv directory
function M.find(start)
  local dir = start and vim.fs.normalize(start)
  while dir do
    for _, name in ipairs(names) do
      local venv = dir .. '/' .. name
      if has_python(venv) then
        return venv
      end
    end
    local parent = vim.fs.dirname(dir)
    dir = parent ~= dir and parent or nil
  end
  local active = vim.env.VIRTUAL_ENV
  if active and active ~= '' and has_python(active) then
    return active
  end
  return nil
end

return M
