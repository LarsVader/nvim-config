-- Shared Visual Studio / MSVC / Windows SDK environment for LSP servers that
-- evaluate MSBuild projects (roslyn.nvim, axsg_lsp). The values describe
-- where VS is installed and therefore differ per PC, so they live in ONE
-- place and can be overridden per machine via the gitignored
-- lua/lars/local.lua:
--
--   return {
--     vs_env = {
--       VSINSTALLDIR = 'C:/Program Files/Microsoft Visual Studio/18/Community/',
--       VCToolsVersion = '14.42.34433',
--       VCToolsInstallDir = '.../VC/Tools/MSVC/14.42.34433/',
--       MSBUILD_EXE_PATH = '.../MSBuild/Current/Bin/MSBuild.exe',
--     },
--   }
--
-- Keys not overridden fall back to the defaults below (this checkout's
-- primary machine).

local M = {}

local defaults = {
	VSINSTALLDIR = 'C:/Program Files/Microsoft Visual Studio/18/Professional/',
	VCInstallDir = 'C:/Program Files/Microsoft Visual Studio/18/Professional/VC/',
	VCTargetsPath = 'C:/Program Files/Microsoft Visual Studio/18/Professional/MSBuild/Microsoft/VC/v180/',
	VCToolsVersion = '14.51.36231',
	VCToolsInstallDir = 'C:/Program Files/Microsoft Visual Studio/18/Professional/VC/Tools/MSVC/14.51.36231/',
	WindowsSdkDir = 'C:/Program Files (x86)/Windows Kits/10/',
	WindowsSdkVersion = '10.0.26100.0',
	VisualStudioVersion = '18.0',
	MSBUILD_EXE_PATH = 'C:/Program Files/Microsoft Visual Studio/18/Professional/MSBuild/Current/Bin/MSBuild.exe',
}

--- Pure merge of defaults with overrides (exposed for tests).
function M._merge(defaults, overrides)
	return vim.tbl_deep_extend('force', defaults, overrides or {})
end

--- Read gitignored lua/lars/local.lua; {} when absent or invalid.
local function local_cfg()
	local ok, cfg = pcall(require, 'lars.local')
	if ok and type(cfg) == 'table' then return cfg end
	return {}
end

--- cmd_env for vim.lsp.config: defaults overridden by local.lua `vs_env`.
function M.env()
	return M._merge(defaults, local_cfg().vs_env)
end

return M
