-- Resolve Windows Documents folder redirection so that
-- all paths use the canonical D:\ location.
-- Without this, plugins (neotest, coverage) see duplicate
-- roots via C:\Users\...\Documents vs D:\Lars\Dokumente.
if vim.fn.has("win32") == 1 then
	local docs = vim.fn.expand("~") .. "\\Documents"
	local docs_lower = docs:lower()
	local target = vim.fn.resolve(docs)

	-- Fix cwd on startup
	local cwd = vim.fn.getcwd()
	if cwd:sub(1, #docs):lower() == docs_lower then
		local resolved = target .. cwd:sub(#docs + 1)
		vim.cmd("cd " .. vim.fn.fnameescape(resolved))
	end

	-- Rewrite buffer names so every plugin sees canonical
	-- paths — prevents neotest/coverage path mismatches.
	vim.api.nvim_create_autocmd("BufReadPost", {
		group = vim.api.nvim_create_augroup(
			"ResolveDocumentsPath", {}),
		callback = function(ev)
			local name = vim.api.nvim_buf_get_name(ev.buf)
			if name:sub(1, #docs):lower() == docs_lower then
				local resolved = target .. name:sub(#docs + 1)
				vim.api.nvim_buf_set_name(ev.buf, resolved)
				vim.cmd("silent! bwipeout #")
			end
		end,
	})
end

-- Clean up stale ShaDa temp files left behind when Neovim is
-- force-closed (e.g. clicking the window X button).
-- Only removes files from before today to avoid interfering
-- with other running instances.
if vim.fn.has("win32") == 1 then
	local shada_dir = vim.fn.stdpath("data") .. "/shada"
	local today = os.date("*t")
	local today_start = os.time({ year = today.year, month = today.month, day = today.day })
	for name, type in vim.fs.dir(shada_dir) do
		if type == "file" and name:match("^main%.shada%.tmp") then
			local path = shada_dir .. "/" .. name
			local stat = vim.uv.fs_stat(path)
			if stat and stat.mtime.sec < today_start then
				os.remove(path)
			end
		end
	end
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = {"cs", "cpp", "h"},
	callback = function()
		vim.opt_local.colorcolumn = "125"
	end,
})

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("XamlImagePreview", {}),
	pattern = "xaml",
	callback = function(ev)
		vim.keymap.set('n', '<M-i>', function()
			local xaml_buf = ev.buf
			local xaml_win = vim.api.nvim_get_current_win()

			local xaml_path = vim.api.nvim_buf_get_name(xaml_buf)
			local xp = require('lars.xaml-preview')
			local png_path, err = xp.to_png(xaml_path)
			if not png_path then
				vim.notify('xaml2png: ' .. (err or ''), vim.log.levels.ERROR)
				return
			end

			xp.seed_identify_cache(png_path)

			local png_buf = vim.fn.bufadd(png_path)
			vim.bo[png_buf].buflisted = true
			vim.api.nvim_win_set_buf(xaml_win, png_buf)
			vim.schedule(function()
				if vim.api.nvim_buf_is_valid(png_buf) then
					require('snacks.image.buf').attach(png_buf)
				end
			end)

			vim.keymap.set('n', '<M-i>', function()
				require('snacks.image.placement').clean()
				vim.api.nvim_win_set_buf(xaml_win, xaml_buf)
			end, { buffer = png_buf, desc = 'XAML: back to XAML source' })
		end, { buffer = ev.buf, desc = 'XAML: toggle image preview' })
	end,
})

local function help_to_float(buf)
	-- Only act on help buffers (BufWinEnter fires for every buffer).
	if vim.bo[buf].filetype ~= "help" then return end

	local win = vim.fn.bufwinid(buf)
	if win == -1 then return end
	-- Already floating (e.g. our own float) → nothing to do.
	if vim.api.nvim_win_get_config(win).relative ~= "" then return end

	local width = math.floor(vim.o.columns * 0.85)
	local height = math.floor(vim.o.lines * 0.85)
	vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = width,
		height = height,
		row = math.floor((vim.o.lines - height) / 2),
		col = math.floor((vim.o.columns - width) / 2),
		border = "rounded",
		title = " Help ",
		title_pos = "center",
	})
	pcall(vim.api.nvim_win_close, win, false)
end

local help_float_group = vim.api.nvim_create_augroup("HelpFloat", {})

-- FileType fires when the help buffer is first created; BufWinEnter covers the
-- case where an existing help buffer is reopened in a split (FileType won't
-- fire again because the buffer already has filetype=help set).
vim.api.nvim_create_autocmd("FileType", {
	group = help_float_group,
	pattern = "help",
	callback = function(ev)
		help_to_float(ev.buf)
	end,
})

vim.api.nvim_create_autocmd("BufWinEnter", {
	group = help_float_group,
	callback = function(ev)
		help_to_float(ev.buf)
	end,
})

vim.api.nvim_create_autocmd({ "VimEnter", "DirChanged" }, {
    group = vim.api.nvim_create_augroup("GitCachePrewarm", {}),
    callback = function()
        vim.defer_fn(function()
            local ok, gc = pcall(require, "lars.git-cache")
            if ok then gc.prewarm() end
        end, 100)
    end,
})

-- In Windows Terminal, make Normal transparent so the profile's
-- background image shows through the editor area. WezTerm uses
-- `text_background_opacity` for the same effect without needing
-- nvim to be transparent, so we leave it opaque there.
if vim.env.WT_SESSION then
	local colorize = function()
		vim.api.nvim_set_hl(0, "Normal", { bg = "none" })
		vim.api.nvim_set_hl(0, "NormalFloat", { bg = "none" })
	end
	local group = vim.api.nvim_create_augroup("Colors", {})
	vim.api.nvim_create_autocmd("ColorScheme", { callback = colorize, group = group, })
	colorize()
end
