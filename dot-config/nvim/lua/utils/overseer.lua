-- lua/utils/overseer.lua
-- Frecency-sorted template picker and "rerun last" for overseer.nvim.
-- Template runs are recorded per working directory in stdpath('state'), so the
-- order and the last template survive a restart of Neovim.

local M = {}

local store_path = vim.fn.stdpath('state') .. '/overseer-frecency.json'
-- Entries that were not used for this many seconds are dropped on write.
local max_age = 90 * 24 * 3600

local function read_store()
  local ok, lines = pcall(vim.fn.readfile, store_path)
  if not ok or #lines == 0 then
    return {}
  end
  local decoded_ok, data = pcall(vim.json.decode, table.concat(lines, '\n'))
  return decoded_ok and type(data) == 'table' and data or {}
end

local function write_store(data)
  local now = os.time()
  for dir, entries in pairs(data) do
    for name, entry in pairs(entries) do
      if now - entry.last > max_age then
        entries[name] = nil
      end
    end
    if vim.tbl_isempty(entries) then
      data[dir] = nil
    end
  end
  vim.fn.mkdir(vim.fn.fnamemodify(store_path, ':h'), 'p')
  vim.fn.writefile({ vim.json.encode(data) }, store_path)
end

-- Zoxide-style score: the run count, weighted by how recent the last run is.
local function score(entry)
  if not entry then
    return 0
  end
  local age = os.time() - entry.last
  local weight = age < 3600 and 4 or age < 86400 and 2 or age < 604800 and 0.5 or 0.25
  return entry.count * weight
end

local function record(dir, name)
  local data = read_store()
  data[dir] = data[dir] or {}
  local entry = data[dir][name] or { count = 0 }
  entry.count = entry.count + 1
  entry.last = os.time()
  data[dir][name] = entry
  write_store(data)
end

-- Same search parameters as :OverseerRun: the directory of the current file,
-- or the working directory for a buffer with no file.
local function search_params()
  local dir = vim.fn.getcwd()
  if vim.bo.buftype == '' then
    local bufname = vim.api.nvim_buf_get_name(0)
    if bufname ~= '' then
      dir = vim.fn.fnamemodify(bufname, ':p:h')
    end
  end
  return { dir = dir, filetype = vim.bo.filetype }
end

local function run_template(name, search)
  record(vim.fn.getcwd(), name)
  require('overseer').run_task({ name = name, search_params = search }, function(_, err)
    if err then
      vim.notify(err, vim.log.levels.ERROR)
    end
  end)
end

-- Pick a template, sorted by frecency for the working directory.
function M.run()
  local search = search_params()
  require('overseer.template').list(search, function(templates)
    templates = vim.tbl_filter(function(tmpl)
      return not tmpl.hide
    end, templates)
    if #templates == 0 then
      vim.notify('No overseer templates found', vim.log.levels.WARN)
      return
    end

    local entries = read_store()[vim.fn.getcwd()] or {}
    local order = {}
    for i, tmpl in ipairs(templates) do
      order[tmpl] = { score = score(entries[tmpl.name]), index = i }
    end
    -- table.sort is not stable, so the overseer order breaks ties.
    table.sort(templates, function(a, b)
      local oa, ob = order[a], order[b]
      if oa.score ~= ob.score then
        return oa.score > ob.score
      end
      return oa.index < ob.index
    end)

    vim.ui.select(templates, {
      prompt = 'Task template:',
      kind = 'overseer_template',
      format_item = function(tmpl)
        return tmpl.desc and string.format('%s (%s)', tmpl.name, tmpl.desc) or tmpl.name
      end,
    }, function(tmpl)
      if tmpl then
        run_template(tmpl.name, search)
      end
    end)
  end)
end

-- Restart the newest task of this session. With no task in this session, run
-- the template that ran last in the working directory.
function M.rerun_last()
  local overseer = require('overseer')
  local tasks = overseer.list_tasks()
  if #tasks > 0 then
    overseer.run_action(tasks[1], 'restart')
    return
  end

  local last_name, last_time
  for name, entry in pairs(read_store()[vim.fn.getcwd()] or {}) do
    if not last_time or entry.last > last_time then
      last_name, last_time = name, entry.last
    end
  end
  if last_name then
    run_template(last_name, search_params())
  else
    vim.notify('No overseer task to rerun', vim.log.levels.WARN)
  end
end

return M
