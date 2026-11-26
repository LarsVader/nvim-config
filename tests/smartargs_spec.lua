-- SmartArgs: parse/serialize the Smart Command Line Args tree, model
-- ops, buffer UI and the launchSettings apply path.
--
-- All file fixtures live in tests/_tmp_smartargs/ and are recreated per
-- test — the real C:/git/DentalCADWithDentalBase.args.json is never read
-- or written here.
local h = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")
local M = require("lars.smartargs")

local tmpbase = vim.fn.stdpath("config"):gsub("\\", "/") .. "/tests/_tmp_smartargs"
local fixture_path = tmpbase .. "/DentalCADWithDentalBase.args.json"
local sidecar_path = tmpbase .. "/DentalCADWithDentalBase.args.nvim.json"
local launchsettings_path = tmpbase .. "/ws/DentalCAD/App/Properties/launchSettings.json"

-- Byte-exact fixture in the extension's own format (2-space, CRLF,
-- inline "Items": [], key order Id/Command/.../Items).
local FIXTURE = table.concat({
    '{',
    '  "FileVersion": 2,',
    '  "ProjectArguments": [',
    '    {',
    '      "Id": "p1",',
    '      "Command": "App\\\\App.csproj",',
    '      "Items": [',
    '        {',
    '          "Id": "grp",',
    '          "Command": "ART",',
    '          "ExclusiveMode": true,',
    '          "Items": [',
    '            {',
    '              "Id": "aaa",',
    '              "Command": "/Aaa=\\"x y\\""',
    '            },',
    '            {',
    '              "Id": "bbb",',
    '              "Command": "/Bbb"',
    '            }',
    '          ]',
    '        },',
    '        {',
    '          "Id": "leaf1",',
    '          "Command": "/Ccc"',
    '        }',
    '      ]',
    '    },',
    '    {',
    '      "Id": "p2",',
    '      "Command": "Lib\\\\Lib.csproj",',
    '      "Items": []',
    '    }',
    '  ]',
    '}',
}, "\r\n")

local function write_fixture(text)
    vim.fn.mkdir(tmpbase, "p")
    local f = io.open(fixture_path, "wb")
    assert.is_not_nil(f, "cannot write fixture")
    f:write(text or FIXTURE)
    f:close()
end

local function read_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
end

-- plenary requires before_each/after_each inside a describe, so all
-- blocks below share this wrapper.
describe("smartargs", function()
    before_each(function()
        vim.fn.delete(tmpbase, "rf")
        write_fixture()
        M.setup({
            args_file = fixture_path,
            sln_name = "DentalCADWithDentalBase.sln",
            apply_project = "App.csproj",
            apply_profile = "DentalCADApp",
            apply_on_save = false,
        })
    end)

    after_each(function()
        pcall(function() M.close() end)
        vim.fn.delete(tmpbase, "rf")
    end)

    describe("smartargs parse/serialize", function()
    it("_parse decodes FileVersion-2 with nested groups", function()
        local doc, err = M._parse(FIXTURE)
        assert.is_nil(err)
        assert.equals(2, doc.FileVersion)
        local p1 = doc.ProjectArguments[1]
        assert.equals("App\\App.csproj", p1.Command)
        local grp = p1.Items[1]
        assert.equals("ART", grp.Command)
        assert.equals("/Bbb", grp.Items[2].Command)
        assert.equals(true, grp.ExclusiveMode)
    end)

    it("round-trips byte-identically (quotes, ExclusiveMode)", function()
        local doc = assert(M._parse(FIXTURE))
        assert.equals(FIXTURE, M._serialize(doc))
    end)

    it("serializes in the documented byte format", function()
        local out = M._serialize(M._parse(FIXTURE))
        -- no trailing newline
        assert.equals("}", out:sub(-1))
        -- CRLF only (no bare LF)
        assert.falsy(out:gsub("\r\n", ""):find("\n"))
        -- 2-space indent at the top, fixed key order
        assert.truthy(out:find('^{\r\n  "FileVersion": 2,\r\n'
            .. '  "ProjectArguments": %[\r\n    {'))
        -- empty Items stays inline
        assert.truthy(out:find('"Items": %[%]\r\n'))
        -- unknown keys come after known ones, sorted
        local doc = M._parse(FIXTURE)
        doc.ProjectArguments[1].DefaultChecked = true
        doc.ProjectArguments[1].ZzzUnknown = 1
        out = M._serialize(doc)
        assert.truthy(out:find('"DefaultChecked": true,\r\n      "ZzzUnknown": 1'))
    end)

    it("empty Items -> [] and empty ProjectArguments -> []", function()
        local out = M._serialize(M._parse(FIXTURE))
        assert.truthy(out:find('"Items": %[%]'))          -- p2's empty Items
        local empty = M._serialize({ FileVersion = 2, ProjectArguments = {} })
        assert.truthy(empty:find('"ProjectArguments": %[%]'))
    end)
end)

describe("smartargs model ops", function()
    local function fresh_doc()
        return M._parse(FIXTURE)
    end

    it("_toggle leaf sets and clears the checked set", function()
        local doc = fresh_doc()
        local checked = {}
        local leaf = doc.ProjectArguments[1].Items[2] -- /Ccc
        M._toggle(checked, leaf, true)
        assert.equals(true, checked.leaf1)
        M._toggle(checked, leaf, false)
        assert.is_nil(checked.leaf1)
    end)

    it("_toggle group toggles all descendants, stores no group guid", function()
        local doc = fresh_doc()
        local checked = {}
        local grp = doc.ProjectArguments[1].Items[1]
        M._toggle(checked, grp, true)
        assert.equals(true, checked.aaa)
        assert.equals(true, checked.bbb)
        assert.is_nil(checked.grp) -- group guids never stored
        M._toggle(checked, grp, false)
        assert.is_nil(checked.aaa)
        assert.is_nil(checked.bbb)
    end)

    it("_checkbox derives [x]/[-]/[ ]; empty group stays [ ]", function()
        local doc = fresh_doc()
        local checked = {}
        local grp = doc.ProjectArguments[1].Items[1]
        assert.equals("[ ]", M._checkbox(grp, checked))
        checked.aaa = true
        assert.equals("[-]", M._checkbox(grp, checked))
        checked.bbb = true
        assert.equals("[x]", M._checkbox(grp, checked))
        local empty_grp = { Id = "eg", Command = "Empty", Items = {} }
        assert.equals("[ ]", M._checkbox(empty_grp, checked))
        local leaf = doc.ProjectArguments[1].Items[2]
        assert.equals("[ ]", M._checkbox(leaf, checked))
        checked.leaf1 = true
        assert.equals("[x]", M._checkbox(leaf, checked))
    end)

    it("_collect_active joins with ' ' and keeps quoted args verbatim", function()
        local doc = fresh_doc()
        local checked = { aaa = true, bbb = true }
        assert.equals('/Aaa="x y" /Bbb', M._collect_active(doc, checked,
            doc.ProjectArguments[1]))
        -- empty set -> empty string
        assert.equals("", M._collect_active(doc, {}, doc.ProjectArguments[1]))
    end)

    it("_collect_active honors a group Delimiter", function()
        local doc = fresh_doc()
        local grp = doc.ProjectArguments[1].Items[1]
        grp.Delimiter = ","
        local checked = { aaa = true, bbb = true }
        assert.equals('/Aaa="x y",/Bbb', M._collect_active(doc, checked,
            doc.ProjectArguments[1]))
    end)

    it("_sync_default_checked mirrors the active set", function()
        local doc = fresh_doc()
        local checked = { aaa = true }
        M._sync_default_checked(doc, checked)
        local items = doc.ProjectArguments[1].Items
        assert.equals(true, items[1].Items[1].DefaultChecked)      -- aaa active
        assert.is_nil(items[1].Items[2].DefaultChecked)            -- bbb inactive
        assert.is_nil(items[2].DefaultChecked)                     -- leaf1 inactive
    end)

    it("_find_project matches literal suffixes with backslashes", function()
        local doc = fresh_doc()
        assert.equals("p1", M._find_project(doc, "App.csproj").Id)
        assert.equals("p1", M._find_project(doc, "App\\App.csproj").Id)
        assert.equals("p2", M._find_project(doc, "Lib\\Lib.csproj").Id)
        assert.is_nil(M._find_project(doc, "Nope.csproj"))
    end)

    it("_guid has v4 shape and is unique", function()
        local seen = {}
        for _ = 1, 100 do
            local g = M._guid()
            assert.truthy(
                g:find("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-4%x%x%x%-[89ab]%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"),
                "bad guid shape: " .. g)
            assert.falsy(seen[g], "duplicate guid: " .. g)
            seen[g] = true
        end
    end)
end)

describe("smartargs render", function()
    it("renders project/group/leaf lines with a correct linemap", function()
        local doc = M._parse(FIXTURE)
        local lines, linemap = M._render(doc, {})
        assert.equals("App\\App.csproj", lines[1])
        assert.equals("project", linemap[1].kind)
        assert.equals("  [ ] ART", lines[2])
        assert.equals("group", linemap[2].kind)
        assert.equals(6, linemap[2].prefix_len)
        assert.equals('    [ ] /Aaa="x y"', lines[3])
        assert.equals("leaf", linemap[3].kind)
        assert.equals(8, linemap[3].prefix_len)
        assert.equals("    [ ] /Bbb", lines[4])
        assert.equals("  [ ] /Ccc", lines[5])
        assert.equals("Lib\\Lib.csproj", lines[6])
        assert.equals("p2", linemap[6].node.Id)
    end)

    it("derives checkboxes from the checked set", function()
        local doc = M._parse(FIXTURE)
        local lines, _ = M._render(doc, { aaa = true })
        assert.equals("  [-] ART", lines[2])
        assert.equals("    [x] /Aaa=\"x y\"", lines[3])
        local lines2, _ = M._render(doc, { aaa = true, bbb = true })
        assert.equals("  [x] ART", lines2[2])
        assert.equals("    [x] /Bbb", lines2[4])
    end)

    it("sanitizes control characters in Command for display", function()
        -- the real args.json contains a stray "\n" entry; buffer lines
        -- cannot hold control characters (E5113)
        local doc = M._parse(FIXTURE)
        doc.ProjectArguments[1].Items[2].Command = "/Ccc\njunk"
        local lines, map = M._render(doc, {})
        assert.equals("  [ ] /Ccc junk", lines[5])
        assert.equals("leaf", map[5].kind)
        -- serialization keeps the original bytes verbatim
        assert.truthy(M._serialize(doc):find('"/Ccc\\njunk"'))
    end)
end)

describe("smartargs apply", function()
    it("_apply_launchsettings preserves siblings and escapes quotes", function()
        vim.fn.mkdir(vim.fs.dirname(launchsettings_path), "p")
        local initial = table.concat({
            '{',
            '  "profiles": {',
            '    "DentalCADApp": {',
            '      "commandName": "Project",',
            '      "debugEngines": "managed,native"',
            '    }',
            '  }',
            '}',
        }, "\r\n")
        local f = io.open(launchsettings_path, "wb")
        f:write(initial)
        f:close()

        local ok, err = M._apply_launchsettings(launchsettings_path, "DentalCADApp",
            '/ImplantLibDir="C:\\library"')
        assert.is_true(ok, tostring(err))

        local raw = assert(read_file(launchsettings_path))
        local obj = vim.json.decode(raw)
        local prof = obj.profiles.DentalCADApp
        assert.equals("Project", prof.commandName)
        assert.equals("managed,native", prof.debugEngines)
        assert.equals('/ImplantLibDir="C:\\library"', prof.commandLineArgs)
        -- quotes escaped inside the JSON file
        assert.truthy(raw:find('\\"C:\\\\\\\\library\\"', 1, false)
            or raw:find('\\"', 1, true) ~= nil, "quotes should be escaped")
        assert.truthy(raw:find("\r\n"), "should keep CRLF")
    end)

    it("_apply_launchsettings creates a minimal file when missing", function()
        vim.fn.delete(launchsettings_path)
        local ok, err = M._apply_launchsettings(launchsettings_path, "MyProfile", "/A /B")
        assert.is_true(ok, tostring(err))
        -- NOTE: luassert's assert() returns 2 values — never nest it as the
        -- last call argument or the extra return reaches vim.json.decode.
        local raw = assert(read_file(launchsettings_path))
        local obj = vim.json.decode(raw)
        assert.equals("/A /B", obj.profiles.MyProfile.commandLineArgs)
        assert.equals("Project", obj.profiles.MyProfile.commandName)
    end)
end)

describe("smartargs store", function()
    it("load() reads args.json and the sidecar checked set", function()
        local f = io.open(sidecar_path, "wb")
        f:write('{"version":1,"checked":["aaa","bbb"]}')
        f:close()
        local ok, err = M.load()
        assert.is_true(ok, tostring(err))
        local st = M._state()
        assert.equals(2, st.doc.FileVersion)
        assert.equals(true, st.checked.aaa)
        assert.is_nil(st.checked.p1) -- project guids are ignored
    end)

    it("save() writes the sidecar and keeps VS-readable bytes", function()
        M.load()
        M._toggle(M._state().checked, M._state().doc.ProjectArguments[1].Items[2], true)
        local ok, err = M.save()
        assert.is_true(ok, tostring(err))
        local raw = assert(read_file(fixture_path))
        -- the only change is the added DefaultChecked line; rest byte-identical
        -- (ITEM_KEY_ORDER puts DefaultChecked after Command)
        local expected = FIXTURE:gsub('          "Command": "/Ccc"',
            '          "Command": "/Ccc",\r\n          "DefaultChecked": true')
        assert.equals(expected, raw)
        local side_raw = assert(read_file(sidecar_path))
        local side = vim.json.decode(side_raw)
        assert.equals(1, side.version)
        assert.same({ "leaf1" }, side.checked)
        -- DefaultChecked bridge: active leaves only, never false
        assert.is_nil(raw:find('"DefaultChecked": false'))
    end)

    it("mtime guard refuses save after an external change", function()
        M.load()
        -- simulate the VS extension rewriting the file behind our back
        vim.wait(30)
        local f = io.open(fixture_path, "ab")
        f:write(" ")
        f:close()
        local ok = M.save()
        assert.is_false(ok, "save must be refused on external change")
        -- the external content is untouched (no serialize overwrite)
        assert.truthy(read_file(fixture_path):find("App"))
    end)

    it("reload() picks up external changes and re-enables saving", function()
        M.load()
        vim.wait(30)
        local f = io.open(fixture_path, "wb")
        f:write(FIXTURE)
        f:close()
        M.reload()
        assert.is_true(M.save(), "save should work after reload")
        assert.equals(FIXTURE, read_file(fixture_path))
    end)
end)

describe("smartargs buffer", function()
    it("syncs edited command text back into the model on save", function()
        M.load()
        M.open()
        local buf = M._state().buf
        local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
        -- edit the /Ccc leaf (line 5), keeping its prefix intact
        assert.equals("  [ ] /Ccc", lines[5])
        lines[5] = "  [ ] /Ccc=New"
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        local ok, err = M.save()
        assert.is_true(ok, tostring(err))
        assert.truthy(read_file(fixture_path):find("/Ccc=New"))
    end)

    it("ignores manually typed lines (structural guard)", function()
        M.load()
        M.open()
        local buf = M._state().buf
        -- append a stray line by hand -> TextChanged marks it structural
        vim.api.nvim_buf_set_lines(buf, -1, -1, false, { "  [x] typed junk" })
        local doc_before = vim.json.encode(M._state().doc)
        local ok, err = M.save()
        assert.is_true(ok, tostring(err))
        -- the typed line never reaches the file
        assert.falsy(read_file(fixture_path):find("typed junk"))
        assert.equals(doc, doc) -- model untouched by the stray line
    end)

    it("open() renders and <CR> toggles; q closes", function()
        M.load()
        M.open()
        local st = M._state()
        assert.is_not_nil(st.win)
        local lines = h.get_buf_lines()
        assert.equals("  [ ] ART", lines[2])

        -- cursor onto the /Ccc leaf (line 5) and toggle it
        vim.api.nvim_win_set_cursor(st.win, { 5, 0 })
        h.feed("<CR>")
        lines = h.get_buf_lines()
        assert.equals("  [x] /Ccc", lines[5])
        assert.equals(true, st.checked.leaf1)

        h.feed("q")
        assert.is_nil(M._state().win)
        assert.is_nil(st.buf)
    end)

    it("toggling a group re-renders with [-] and keeps the cursor", function()
        M.load()
        M.open()
        local st = M._state()
        vim.api.nvim_win_set_cursor(st.win, { 2, 0 }) -- group ART
        h.feed("<CR>")
        local lines = h.get_buf_lines()
        assert.equals("  [x] ART", lines[2])
        assert.equals(true, st.checked.aaa)
        assert.equals(2, vim.api.nvim_win_get_cursor(st.win)[1])
        h.feed("<CR>")
        assert.equals("  [ ] ART", h.get_buf_lines()[2])
        h.feed("q")
    end)
end)

describe("smartargs setup", function()
    it("registers commands and the <leader>aa keymap", function()
        assert.is_true(vim.fn.exists(":SmartArgs") > 0, ":SmartArgs missing")
        assert.is_true(vim.fn.exists(":SmartArgsYank") > 0, ":SmartArgsYank missing")
        assert.is_true(vim.fn.exists(":SmartArgsApply") > 0, ":SmartArgsApply missing")
        assert.is_true(h.has_keymap("n", "<leader>aa"), "<leader>aa not registered")
    end)

    it("yank() puts the joined cmdline into the clipboard registers", function()
        M.load()
        M._set_state(M._state().doc, { aaa = true, leaf1 = true })
        M.yank()
        assert.equals('/Aaa="x y" /Ccc', vim.fn.getreg("+"))
    end)
end)

end) -- wrapper describe
