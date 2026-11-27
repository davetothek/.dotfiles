-- SPDX-License-Identifier: MIT
-- snacks.nvim: the image module only (eager).
--
-- Renders the images and the ```mermaid fences of a markdown buffer inline,
-- through the kitty graphics protocol (Ghostty; tmux needs allow-passthrough).
-- External tools: mmdc (mermaid-cli) for diagrams, magick for every format
-- except PNG. mise installs both from conf.d/10-dev.toml.
-- `:checkhealth snacks` reports the terminal detection and the tools.
--
-- Eager load: snacks starts the image module on the first BufReadPre and
-- attaches it to a buffer on FileType. A FileType trigger loads snacks after
-- both events of the first markdown buffer, so that buffer gets no images.
-- With only the image module enabled, setup creates a few autocmds.
--
-- mmdc starts a headless Chrome. The Ubuntu 24.04 kernel blocks unprivileged
-- user namespaces (apparmor_restrict_unprivileged_userns=1), and no root is
-- available to change it, so the Chrome sandbox cannot start. A puppeteer
-- config with --no-sandbox goes to mmdc through -p. The input is the local
-- diagram text only, and mermaid parses it with its strict security level.

require('utils.lazy').add({
  src = 'https://github.com/folke/snacks.nvim',
  lazy = false,
  opts = function()
    -- In a container, Ghostty runs on the host and cannot open a file path
    -- inside the container. Snacks sends a local terminal only the path of
    -- the image file. SNACKS_SSH marks the session as remote, so snacks sends
    -- the image data in the escape sequence. An explicit value is kept.
    if vim.env.SNACKS_SSH == nil and vim.uv.fs_stat('/.dockerenv') then
      vim.env.SNACKS_SSH = '1'
    end
    local pptr = vim.fn.stdpath('cache') .. '/snacks/mmdc-puppeteer.json'
    if vim.fn.filereadable(pptr) == 0 then
      vim.fn.mkdir(vim.fs.dirname(pptr), 'p')
      vim.fn.writefile({ '{"args":["--no-sandbox"]}' }, pptr)
    end
    return {
      image = {
        enabled = true,
        -- mmdc renders at about 1600 px, far wider than any window, and
        -- snacks never scales an image up, so these caps set the size.
        -- snacks also caps an image at the window width, so a narrow window
        -- or a split shrinks it further. max_height keeps a tall diagram to
        -- about half a full-height window.
        doc = { max_width = 150, max_height = 60 },
        convert = {
          mermaid = function()
            local theme = vim.o.background == 'light' and 'neutral' or 'dark'
            -- stylua: ignore
            return {
              '-p', pptr, '-i', '{src}', '-o', '{file}',
              '-b', 'transparent', '-t', theme, '-s', '{scale}',
            }
          end,
        },
      },
    }
  end,
})
