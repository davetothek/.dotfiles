-- Open `file:line:col` paths from the command line and from :edit.
-- Eager: the plugin rewrites startup arguments, so it must load before them.
require('utils.lazy').add({
  src = 'https://github.com/wsdjeg/vim-fetch',
  lazy = false,
})
