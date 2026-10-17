-- lsp/gdscript.lua
-- SPDX-License-Identifier: MIT
-- Base config from nvim-lspconfig. The server runs inside the Godot editor and
-- listens on TCP port 6005 ($GDScript_Port overrides it), so it is available
-- only while the editor has the project open. Mason has no package for it.
return {}
