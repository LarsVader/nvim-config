-- lua/lars/vsenv.lua: shared VS/MSVC env for roslyn + axsg_lsp, with
-- per-PC overrides from the gitignored lua/lars/local.lua.
describe("vsenv", function()
	local vsenv = require('lars.vsenv')

	after_each(function()
		-- A stubbed lars.local must not leak into other spec files.
		package.loaded['lars.local'] = nil
		package.preload['lars.local'] = nil
	end)

	it("env() provides all VS/SDK keys", function()
		local env = vsenv.env()
		for _, key in ipairs({
			'VSINSTALLDIR', 'VCInstallDir', 'VCTargetsPath', 'VCToolsVersion',
			'VCToolsInstallDir', 'WindowsSdkDir', 'WindowsSdkVersion',
			'VisualStudioVersion', 'MSBUILD_EXE_PATH',
		}) do
			assert.is_string(env[key], key .. " missing from vsenv env()")
		end
	end)

	it("env() wins for keys overridden in lua/lars/local.lua", function()
		package.preload['lars.local'] = function()
			return { vs_env = { VCToolsVersion = '99.99.99999' } }
		end
		local env = vsenv.env()
		assert.equals('99.99.99999', env.VCToolsVersion)
		-- non-overridden keys survive the merge
		assert.is_string(env.VSINSTALLDIR)
		assert.is_string(env.MSBUILD_EXE_PATH)
	end)

	it("env() falls back to defaults when local.lua is absent", function()
		-- nothing on the require path -> local_cfg() must degrade to {}
		package.loaded['lars.local'] = nil
		local env = vsenv.env()
		assert.is_string(env.VSINSTALLDIR)
		assert.is_string(env.VCToolsVersion)
	end)

	it("_merge keeps defaults for nil/empty overrides", function()
		local base = { A = '1', B = '2' }
		assert.are.same(base, vsenv._merge(base, nil))
		assert.are.same(base, vsenv._merge(base, {}))
	end)

	it("_merge applies overrides on top of defaults", function()
		local merged = vsenv._merge({ A = '1', B = '2' }, { B = 'x' })
		assert.equals('1', merged.A)
		assert.equals('x', merged.B)
	end)
end)
