-- lua/core/lsp/on_attach.lua
-- SPDX-License-Identifier: MIT
-- Per-buffer LspAttach handler; global toggle defaults live in core.lsp.init.

local keymaps = require('core.lsp.keymaps')

return function(args)
  local bufnr = args.buf
  local client = vim.lsp.get_client_by_id(args.data.client_id)
  if not client then
    return
  end

  keymaps.setup(bufnr)

  if
    client:supports_method(vim.lsp.protocol.Methods.textDocument_inlayHint, bufnr)
    and vim.g.inlay_hints_enabled
  then
    vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
  end

  if
    client:supports_method(vim.lsp.protocol.Methods.textDocument_onTypeFormatting, bufnr)
    and vim.g.on_type_formatting_enabled
  then
    vim.lsp.on_type_formatting.enable(true, { bufnr = bufnr })
  end
end
