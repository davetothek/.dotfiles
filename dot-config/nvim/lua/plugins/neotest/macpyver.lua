-- SPDX-License-Identifier: MIT
-- neotest adapter for MacPyver YAML specifications (loaded by `plugin/neotest.lua`).
--
-- The MacPyver pytest plugin collects a specification file as one pytest file
-- and each of its cases as one item. This adapter finds the cases in the YAML
-- with treesitter, runs pytest on the file, and reads the JUnit XML back. The
-- repository `pyproject.toml` loads the plugin and gives it the base path with
-- paths relative to the repository root, so pytest starts from that root.
--
-- A case is selected by its 1-based index with `--macpyver-cases`, not by its
-- pytest node id: a purpose can hold `[`, which pytest refuses on the command
-- line. The JUnit `name` of a case starts with the same index, so a result maps
-- back to the n-th case of its file in YAML order.

local lib = require('neotest.lib')

local M = { name = 'neotest-macpyver' }

M.root = lib.files.match_root_pattern('pyproject.toml', '.git')

-- The folders that hold specifications on this machine, one path fragment per
-- line. The file is outside the dotfiles, so the folder names of work projects
-- stay out of this public repo. Without the file, every folder counts.
local function spec_dirs()
  local ok, lines = pcall(vim.fn.readfile, vim.fn.stdpath('data') .. '/macpyver-spec-dirs')
  if not ok then
    return {}
  end
  return vim.tbl_filter(function(line)
    return line:match('%S') and not line:match('^%s*#')
  end, lines)
end

-- neotest calls is_test_file in an async context, where vim.fn cannot run, so
-- the list is read once, when the module loads.
local dirs = spec_dirs()

local function in_spec_dir(path)
  if #dirs == 0 then
    return true
  end
  for _, dir in ipairs(dirs) do
    if path:find(dir, 1, true) then
      return true
    end
  end
  return false
end

-- A specification holds a top-level `cases` sequence and a `metadata` map; the
-- other YAML files are data of the tests. The read is synchronous:
-- `plugins.neotest.auto` calls this outside an async context, where
-- `lib.files.read` cannot run.

function M.is_test_file(path)
  if not path:match('%.ya?ml$') or not in_spec_dir(path) then
    return false
  end
  local file = io.open(path, 'r')
  if not file then
    return false
  end
  local content = '\n' .. (file:read('a') or '')
  file:close()
  return content:find('\ncases:', 1, true) ~= nil and content:find('\nmetadata:', 1, true) ~= nil
end

-- Each item of the `cases` sequence that has a `purpose` is one test. The
-- purpose is the test name; the whole item is the test range.
local query = [[
  (block_mapping_pair
    key: (flow_node (plain_scalar (string_scalar) @_cases))
    value: (block_node (block_sequence
      (block_sequence_item
        (block_node (block_mapping
          (block_mapping_pair
            key: (flow_node (plain_scalar (string_scalar) @_purpose))
            value: (_) @test.name)))) @test.definition))
    (#eq? @_cases "cases")
    (#eq? @_purpose "purpose"))
]]

local function build_position(file_path, source, captured_nodes)
  local name = vim.treesitter.get_node_text(captured_nodes['test.name'], source)
  name = name:gsub('^%s*["\']', ''):gsub('["\']%s*$', '')
  local range = { captured_nodes['test.definition']:range() }
  return { type = 'test', path = file_path, name = name, range = range }
end

-- Two cases may share a purpose, so the line is the id, not the name.
local function position_id(position)
  if position.type == 'file' then
    return position.path
  end
  return position.path .. '::' .. (position.range[1] + 1)
end

function M.discover_positions(path)
  return lib.treesitter.parse_positions(path, query, {
    build_position = build_position,
    position_id = position_id,
    nested_tests = false,
    require_namespaces = false,
  })
end

-- The venv of the checkout, the way the language servers find it, or the
-- `python` of the active environment.
local function interpreter(root)
  local venv = require('utils.venv').find(root)
  if venv then
    return venv .. '/bin/python'
  end
  return vim.fn.exepath('python') ~= '' and 'python' or 'python3'
end

-- The tests of a file node in YAML order.
local function cases_of(file_node)
  local cases = {}
  for _, child in ipairs(file_node:children()) do
    if child:data().type == 'test' then
      table.insert(cases, child)
    end
  end
  table.sort(cases, function(a, b)
    return a:data().range[1] < b:data().range[1]
  end)
  return cases
end

-- The 1-based index of a test node among the cases of its file.
local function case_index(test_node)
  local id = test_node:data().id
  for index, case in ipairs(cases_of(test_node:parent())) do
    if case:data().id == id then
      return index
    end
  end
  return nil
end

function M.build_spec(args)
  local tree = args.tree
  local position = tree:data()
  local root = M.root(position.path) or vim.uv.cwd()
  local results_path = require('neotest.async').fn.tempname() .. '.xml'
  local command = {
    interpreter(root),
    '-m',
    'pytest',
    -- No capture, so the output panel shows the log of a run live.
    '-s',
    -- The failure report of pytest repeats the captured log, with every
    -- DEBUG record of the resources. The live log already shows the run.
    '--show-capture=no',
    '-p',
    'no:cacheprovider',
    '--junitxml=' .. results_path,
    position.path,
  }
  if position.type == 'test' then
    local index = case_index(tree)
    if index then
      table.insert(command, '--macpyver-cases=[' .. index .. ']')
    end
  end
  vim.list_extend(command, args.extra_args or {})
  return {
    command = command,
    cwd = root,
    context = { results_path = results_path, root = root },
  }
end

local entities = { lt = '<', gt = '>', amp = '&', quot = '"', apos = "'" }

local function unescape(text)
  text = text:gsub('&#(%d+);', function(code)
    return string.char(tonumber(code))
  end)
  return (text:gsub('&(%a+);', entities))
end

local function attribute(tag, name)
  local value = tag:match('%s' .. name .. '="([^"]*)"')
  return value and unescape(value) or nil
end

-- Each <testcase> of the JUnit XML: its class name, its name, its status and
-- the message of the failure, the error or the skip.
local function testcases(xml)
  local cases = {}
  local position = 1
  while true do
    local start, stop = xml:find('<testcase%s[^>]*>', position)
    if not start then
      break
    end
    local tag = xml:sub(start, stop)
    local body = ''
    if tag:sub(-2) ~= '/>' then
      local close_start, close_stop = xml:find('</testcase>', stop, true)
      body = xml:sub(stop + 1, (close_start or stop + 1) - 1)
      stop = close_stop or stop
    end
    local status, detail = 'passed', nil
    for child, tag_status in pairs({ failure = 'failed', error = 'failed', skipped = 'skipped' }) do
      local child_tag = body:match('<' .. child .. '%s[^>]*>') or body:match('<' .. child .. '>')
      if child_tag then
        status = tag_status
        detail = attribute(child_tag, 'message') or child_tag
      end
    end
    table.insert(cases, {
      classname = attribute(tag, 'classname') or '',
      name = attribute(tag, 'name') or '',
      status = status,
      short = detail,
    })
    position = stop + 1
  end
  return cases
end

-- The JUnit class name is the path of the file with `.` for `/`, then the
-- class of the specification. pytest builds it from the node id, which may be
-- absolute or relative to the root, so both forms match.
local function prefixes(path, root)
  local list = { (path:gsub('/', '.')) .. '.' }
  if root and path:sub(1, #root + 1) == root .. '/' then
    table.insert(list, (path:sub(#root + 2):gsub('/', '.')) .. '.')
  end
  return list
end

local function file_of(classname, files)
  local best, best_length = nil, 0
  for _, file in ipairs(files) do
    for _, prefix in ipairs(file.prefixes) do
      if #prefix > best_length and classname:sub(1, #prefix) == prefix then
        best, best_length = file, #prefix
      end
    end
  end
  return best
end

function M.results(spec, result, tree)
  local results = {}
  local ok, xml = pcall(lib.files.read, spec.context.results_path)
  if not ok then
    -- pytest wrote no report, so the run stopped before the tests.
    for _, node in tree:iter_nodes() do
      local data = node:data()
      if data.type == 'test' then
        results[data.id] = { status = 'failed', output = result.output }
      end
    end
    return results
  end

  local files = {}
  for _, node in tree:iter_nodes() do
    local data = node:data()
    if data.type == 'file' then
      table.insert(
        files,
        { prefixes = prefixes(data.path, spec.context.root), cases = cases_of(node) }
      )
    end
  end

  for _, case in ipairs(testcases(xml)) do
    local file = file_of(case.classname, files)
    local index = tonumber(case.name:match('^(%d+):'))
    local node = file and index and file.cases[index]
    if node then
      results[node:data().id] = { status = case.status, short = case.short, output = result.output }
    end
  end
  return results
end

return M
