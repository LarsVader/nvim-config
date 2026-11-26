return {
	{
		-- nicely themed status bar showing mode git branch etc.
		"nvim-lualine/lualine.nvim",
		enabled = true,
		dependencies = { "nvim-tree/nvim-web-devicons" },
		opts = {
			options = {
				icons_enabled = true,
				theme = 'dracula',
				component_separators = { left = '', right = ''},
				section_separators = { left = '', right = ''},
				disabled_filetypes = {
					statusline = {},
					winbar = {},
				},
				ignore_focus = {},
				always_divide_middle = true,
				globalstatus = false,
				refresh = {
					statusline = 1000,
					tabline = 1000,
					winbar = 1000,
				}
			},
			sections = {
				lualine_a = {'mode'},
				lualine_b = {
					'branch',
					-- "⟳ rebase 2/4" while a rebase is in progress, hidden otherwise.
					-- Disabled: the component causes noticeable performance problems
					-- (it re-runs git on every statusline refresh). Revisit later.
					-- {
					-- 	function() return require("lars.snacks-rebase").lualine() end,
					-- 	color = { fg = '#ffb86c' }, -- dracula orange
					-- },
					'diff',
					'diagnostics',
				},
				lualine_c = {{
					'filename',
					path = 1,
				}},
				lualine_x = {'encoding', 'fileformat', 'filetype'},
				lualine_y = {'progress'},
				lualine_z = {'location'}
			},
			inactive_sections = {
				lualine_a = {},
				lualine_b = {},
				lualine_c = {'filename'},
				lualine_x = {'location'},
				lualine_y = {},
				lualine_z = {}
			},
			tabline = {},
			winbar = {},
			inactive_winbar = {},
			extensions = {}
		}
	},
}
