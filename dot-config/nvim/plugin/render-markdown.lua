-- SPDX-License-Identifier: MIT
-- render-markdown.nvim: enhanced markdown rendering (loaded on FileType markdown).

-- Heading numbers start at level 2 when the document has at most one level-1
-- heading, because that heading is the document title. The heading icon
-- callback gets no buffer, so a custom handler counts the level-1 headings
-- first. The custom handler runs just before the builtin handler of the same
-- tree, so the count belongs to the tree that the icon callback renders.
local h1_query
local skip_h1 = false

local function count_h1(ctx)
  h1_query = h1_query or vim.treesitter.query.parse('markdown', '(atx_heading (atx_h1_marker)) @h1')
  local count = 0
  for _ in h1_query:iter_captures(ctx.root, ctx.buf) do
    count = count + 1
    if count > 1 then
      break
    end
  end
  skip_h1 = count <= 1
  return {}
end

local function heading_number(ctx)
  local first = skip_h1 and 2 or 1
  if ctx.level < first then
    -- An empty icon hides the '#' marker of the title and shows no number.
    return ''
  end
  return table.concat(ctx.sections, '.', first) .. '. '
end

require('utils.lazy').add({
  src = 'https://github.com/MeanderingProgrammer/render-markdown.nvim',
  ft = 'markdown',
  opts = {
    anti_conceal = { enabled = false },
    file_types = { 'markdown' },
    html = { comment = { conceal = true } },
    code = {
      style = 'full',
      sign = true,
      width = 'block',
      position = 'none',
      border = 'none',
      highlight = 'RenderMarkdownCode',
    },
    heading = {
      enable = true,
      left_pad = 1,
      right_pad = 1,
      width = 'block',
      sign = true,
      icons = heading_number,
    },
    custom_handlers = {
      markdown = { extends = true, parse = count_h1 },
    },
    checkbox = {
      unchecked = { icon = '󰄱 ' },
      checked = { icon = '󰄵 ' },
      custom = {
        todo = { raw = '[-]', rendered = '󰡖 ', highlight = 'RenderMarkdownTodo' },
        in_progress = { raw = '[/]', rendered = '󰦖 ', highlight = 'RenderMarkdownWarn' },
        waiting = { raw = '[>]', rendered = '󰅐 ', highlight = 'RenderMarkdownHint' },
      },
    },
  },
})
