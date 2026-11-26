local M = {}

local DEFAULT_SIZE = 256

-- xaml2png.exe lives outside this repo (separate project) and its location
-- is PC-specific: override via gitignored lua/lars/local.lua, e.g.
--   return { xaml2png = 'D:/tools/xaml2png.exe' }
local function xaml2png_exe()
	local ok, cfg = pcall(require, 'lars.local')
	if ok and type(cfg) == 'table' and cfg.xaml2png then
		return cfg.xaml2png
	end
	return 'C:/git/xaml2png/bin/publish/xaml2png.exe'
end

-- Convert a XAML file to a temp PNG via xaml2png.
-- Returns the PNG path on success, or nil + error string on failure.
function M.to_png(xaml_path)
	local result = vim.fn.system({ xaml2png_exe(), xaml_path })
	local png_path = result:gsub('%s+$', '')
	if vim.v.shell_error ~= 0 then
		return nil, png_path
	end
	return png_path
end

-- Pre-create snacks' identify cache file so the identify step (which needs
-- ImageMagick) is considered done and skipped. Replicates the prefix formula
-- from snacks.nvim/lua/snacks/image/convert.lua.
function M.seed_identify_cache(png_path, width, height)
	width = width or DEFAULT_SIZE
	height = height or DEFAULT_SIZE
	local cache = vim.fn.stdpath("cache") .. "/snacks/image"
	vim.fn.mkdir(cache, "p")
	local norm = vim.fs.normalize(vim.fn.fnamemodify(png_path, ":p"))
	local base = vim.fn.fnamemodify(png_path, ":t:r"):gsub("[^%w%.]+", "-")
	local prefix = vim.fn.sha256(norm .. 0):sub(1, 8) .. "-" .. base
	local info_path = cache .. "/" .. prefix .. ".png.info"
	if not vim.uv.fs_stat(info_path) then
		local fd = io.open(info_path, "w")
		if fd then
			fd:write(("PNG %dx%d 96x96"):format(width, height))
			fd:close()
		end
	end
end

return M
