-- Intelephense LSP for PHP.
-- Binary: installed via Mason (:MasonInstall intelephense).
--
-- We supply the bare cmd + filetype/root config here; nvim-lspconfig
-- ships sensible default settings for intelephense that vim.lsp.config
-- merges in. Completion capabilities are advertised globally via
-- vim.lsp.config('*') (see nvim-lsp-config.lua).
vim.lsp.config('intelephense', {
	cmd = { vim.fn.stdpath('data') .. '/mason/bin/intelephense.cmd', '--stdio' },
	filetypes = { 'php' },
	root_markers = { 'composer.json', '.git' },
})
vim.lsp.enable('intelephense')

return {}
