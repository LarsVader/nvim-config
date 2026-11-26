-- SmartArgs: edit the "Smart Command Line Args" (VS extension) argument
-- tree inside Neovim.
--
-- The VS extension stores its argument tree in a shared JSON file
-- (DentalCADWithDentalBase.args.json at the C:\git root). This module
-- renders that tree in a float, lets you edit entries, toggle which ones
-- are active, and writes:
--
--   * the tree back to args.json (byte-compatible: 2-space indent, CRLF,
--     inline "Items": [], fixed key order)
--   * the active set into a sidecar file (...args.nvim.json, keyed by the
--     entries' stable GUIDs)
--   * the joined active args into the project's launchSettings.json as
--     profiles.<profile>.commandLineArgs, so VS F5 and the repo's
--     `make run-*` targets pick them up
--
-- The VS extension stays installed (it injects args at F5). On save the
-- active set is mirrored into each item's DefaultChecked field; in VS,
-- right-click a project -> "Reset to default checked" adopts exactly the
-- Neovim active set.
--
-- Every save is guarded by the file mtime: the extension rewrites
-- args.json spontaneously (which once destroyed the file), so a save is
-- refused when the file changed on disk since it was loaded.

local M = {}

local uv = vim.uv or vim.loop

-- SmartArgs is opt-in per PC (the args file path and the solution/project
-- names are checkout-specific): machines that use it declare it in the
-- gitignored lua/lars/local.lua ({ smartargs = { ... } }) — see
-- lua/lars/init.lua. There are deliberately no defaults for those keys.
local defaults = {
    -- Path of the Smart Command Line Args JSON file (required)
    args_file = nil,
    -- Solution used to locate the workspace for launchSettings.json
    sln_name = nil,
    -- Project (suffix of the project "Command" path) and launch profile
    -- that receive the joined command line args
    apply_project = nil,
    apply_profile = nil,
    -- Mirror the active set into each item's DefaultChecked on save
    -- (the bridge for VS "Reset to default checked")
    sync_default_checked = true,
    -- Also run apply() after every save
    apply_on_save = false,
}

local config = vim.deepcopy(defaults)

-- Runtime state (doc/checked survive while loaded; buffer related fields
-- only while the tree float is open)
local state = {
    doc = nil,     -- decoded args.json: { FileVersion, ProjectArguments, ... }
    checked = {},  -- active set: { [leaf guid] = true }
    linemap = {},  -- lnum -> { node, kind = 'project'|'group'|'leaf', depth, prefix_len }
    mtime = nil,   -- mtime (ms) at load / after own write; nil = unknown
    buf = nil,
    win = nil,
    ns = nil,
    structural = false, -- manual line insert/delete detected -> skip text sync
    rendering = false,
    seeded = false,
}

-- Key order used when serializing. The args.json item order matches the
-- Smart Command Line Args class declaration order, so our files look
-- exactly like ones written by the extension. Unknown keys (added by
-- future extension versions) are appended after the known ones, sorted.
local DOC_KEY_ORDER = { 'FileVersion', 'ProjectArguments' }
local ITEM_KEY_ORDER = {
    'Id', 'Command', 'ProjectConfig', 'ProjectPlatform', 'LaunchProfile',
    'ExclusiveMode', 'Delimiter', 'Postfix', 'Prefix', 'Items',
    'DefaultChecked', 'Type',
}
local LS_TOP_KEY_ORDER = { 'profiles' }
local PROFILE_KEY_ORDER = {
    'commandName', 'executablePath', 'workingDirectory',
    'commandLineArgs', 'debugEngines',
}

-- ---------------------------------------------------------------------------
-- JSON encoding / decoding
-- ---------------------------------------------------------------------------

-- Encode one scalar (string, number, boolean, vim.NIL). vim.json.encode
-- handles escaping (quotes inside args like /LibDir="C:\library") and
-- emits nil/vim.NIL as "null".
local function encode_scalar(v)
    return vim.json.encode(v)
end

-- Generic encoder for arbitrary decoded JSON (launchSettings leftovers,
-- unknown fields): object keys sorted, empty tables become "{}", arrays
-- detected via their first key. Uses CRLF; callers normalize if needed.
local function encode_plain(v, indent)
    if type(v) ~= 'table' then
        return encode_scalar(v)
    end
    local pad, pad2 = string.rep(' ', indent), string.rep(' ', indent + 2)
    if next(v) == nil then
        return v[1] ~= nil and '[]' or '{}'
    end
    if v[1] ~= nil then
        local parts = {}
        for _, item in ipairs(v) do
            parts[#parts + 1] = pad2 .. encode_plain(item, indent + 2)
        end
        return '[\r\n' .. table.concat(parts, ',\r\n') .. '\r\n' .. pad .. ']'
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        parts[#parts + 1] = pad2 .. vim.json.encode(k) .. ': '
            .. encode_plain(v[k], indent + 2)
    end
    return '{\r\n' .. table.concat(parts, ',\r\n') .. '\r\n' .. pad .. '}'
end

-- Forward declarations: item nodes and their Items arrays recurse into
-- each other (item -> "Items" -> item), so both locals must exist before
-- the bodies that capture them are defined.
local encode_item_node
local encode_items_array

-- Encode the args.json "Items" array of a node (empty -> inline []).
encode_items_array = function(items, indent)
    if type(items) ~= 'table' then return '[]' end
    if next(items) == nil then return '[]' end
    local pad, pad2 = string.rep(' ', indent), string.rep(' ', indent + 2)
    local parts = {}
    for _, item in ipairs(items) do
        if type(item) == 'table' then
            parts[#parts + 1] = pad2 .. encode_item_node(item, indent + 2)
        else
            parts[#parts + 1] = pad2 .. encode_scalar(item)
        end
    end
    return '[\r\n' .. table.concat(parts, ',\r\n') .. '\r\n' .. pad .. ']'
end

-- Encode an object with its known keys first (in key_order) and unknown
-- keys appended sorted. The key named items_key holds an items array;
-- all other values are scalars or generic (nested) JSON.
local function encode_ordered_object(obj, indent, key_order, items_key)
    local pad, pad2 = string.rep(' ', indent), string.rep(' ', indent + 2)
    local known, present = {}, {}
    for _, k in ipairs(key_order) do
        if obj[k] ~= nil then
            known[#known + 1] = k
            present[k] = true
        end
    end
    local unknown = {}
    for k in pairs(obj) do
        if not present[k] then unknown[#unknown + 1] = k end
    end
    table.sort(unknown)
    local parts = {}
    local function emit(k, v)
        if k == items_key then
            parts[#parts + 1] = pad2 .. vim.json.encode(k) .. ': '
                .. encode_items_array(v, indent + 2)
        elseif type(v) == 'table' then
            parts[#parts + 1] = pad2 .. vim.json.encode(k) .. ': '
                .. encode_plain(v, indent + 2)
        else
            parts[#parts + 1] = pad2 .. vim.json.encode(k) .. ': ' .. encode_scalar(v)
        end
    end
    for _, k in ipairs(known) do emit(k, obj[k]) end
    for _, k in ipairs(unknown) do emit(k, obj[k]) end
    return '{\r\n' .. table.concat(parts, ',\r\n') .. '\r\n' .. pad .. '}'
end

-- One args.json item node (project or group/leaf entry) in the
-- extension's own key order.
encode_item_node = function(node, indent)
    return encode_ordered_object(node, indent, ITEM_KEY_ORDER, 'Items')
end

-- launchSettings.json: top-level keys in order (then sorted); the
-- profiles object is name-keyed, each profile gets its own key order.
local function encode_launchsettings(doc, eol)
    local known, present = {}, {}
    for _, k in ipairs(LS_TOP_KEY_ORDER) do
        if doc[k] ~= nil then
            known[#known + 1] = k
            present[k] = true
        end
    end
    local unknown = {}
    for k in pairs(doc) do
        if not present[k] then unknown[#unknown + 1] = k end
    end
    table.sort(unknown)

    local function encode_profiles(profiles)
        local names = {}
        for name in pairs(profiles) do names[#names + 1] = name end
        table.sort(names)
        if #names == 0 then return '{}' end
        local parts = {}
        for _, name in ipairs(names) do
            local prof = profiles[name]
            parts[#parts + 1] = string.rep(' ', 4) .. vim.json.encode(name) .. ': '
                .. (type(prof) == 'table'
                    and encode_ordered_object(prof, 4, PROFILE_KEY_ORDER)
                    or encode_plain(prof, 4))
        end
        return '{\r\n' .. table.concat(parts, ',\r\n') .. '\r\n  }'
    end

    local parts = {}
    for _, k in ipairs(known) do
        local v = doc[k]
        if k == 'profiles' and type(v) == 'table' then
            parts[#parts + 1] = '  "profiles": ' .. encode_profiles(v)
        elseif type(v) == 'table' then
            parts[#parts + 1] = '  ' .. vim.json.encode(k) .. ': ' .. encode_plain(v, 2)
        else
            parts[#parts + 1] = '  ' .. vim.json.encode(k) .. ': ' .. encode_scalar(v)
        end
    end
    for _, k in ipairs(unknown) do
        local v = doc[k]
        if type(v) == 'table' then
            parts[#parts + 1] = '  ' .. vim.json.encode(k) .. ': ' .. encode_plain(v, 2)
        else
            parts[#parts + 1] = '  ' .. vim.json.encode(k) .. ': ' .. encode_scalar(v)
        end
    end
    local text = '{\r\n' .. table.concat(parts, ',\r\n') .. '\r\n}'
    if eol ~= '\r\n' then text = text:gsub('\r\n', eol) end
    return text
end

-- ---------------------------------------------------------------------------
-- Pure helpers (M._*): parse, serialize, model ops
-- ---------------------------------------------------------------------------

--- Parse args.json text into the document model (the decoded table).
---@param text string
---@return table|nil doc
---@return string|nil error message
function M._parse(text)
    local ok, obj = pcall(vim.json.decode, text)
    if not ok then
        return nil, tostring(obj)
    end
    if type(obj) ~= 'table' or type(obj.ProjectArguments) ~= 'table' then
        return nil, 'not a Smart Command Line Args file (missing ProjectArguments)'
    end
    return obj
end

--- Serialize the document model to args.json bytes: 2-space indent, CRLF,
--- inline "Items": [] for empty arrays, no trailing newline.
---@param doc table
---@return string
function M._serialize(doc)
    local parts = {}
    for _, k in ipairs(DOC_KEY_ORDER) do
        if k == 'ProjectArguments' then
            parts[#parts + 1] = '  "ProjectArguments": '
                .. encode_items_array(doc.ProjectArguments or {}, 2)
        elseif doc[k] ~= nil then
            parts[#parts + 1] = '  ' .. vim.json.encode(k) .. ': '
                .. (type(doc[k]) == 'table' and encode_plain(doc[k], 2) or encode_scalar(doc[k]))
        end
    end
    -- unknown top-level keys, sorted
    local known = { FileVersion = true, ProjectArguments = true }
    local unknown = {}
    for k in pairs(doc) do
        if not known[k] then unknown[#unknown + 1] = k end
    end
    table.sort(unknown)
    for _, k in ipairs(unknown) do
        parts[#parts + 1] = '  ' .. vim.json.encode(k) .. ': '
            .. (type(doc[k]) == 'table' and encode_plain(doc[k], 2) or encode_scalar(doc[k]))
    end
    return '{\r\n' .. table.concat(parts, ',\r\n') .. '\r\n}'
end

-- Is this node a leaf (plain argument) rather than a group/project?
local function is_leaf(node)
    return type(node) ~= 'table' or type(node.Items) ~= 'table'
end

-- Walk all items of an items array, depth first.
local function each_item(items, fn, depth)
    depth = depth or 1
    for _, node in ipairs(items) do
        fn(node, depth)
        if type(node.Items) == 'table' then
            each_item(node.Items, fn, depth + 1)
        end
    end
end

--- Collect the leaf Ids of a subtree. A leaf is its own single leaf
--- (so its checkbox reflects itself); a group returns its descendants
--- and its own guid is never included.
---@param node table project, group or leaf node
---@return string[] guids
function M._leaf_ids(node)
    if type(node.Items) ~= 'table' then
        return node.Id ~= nil and { node.Id } or {}
    end
    local ids = {}
    for _, item in ipairs(node.Items) do
        for _, id in ipairs(M._leaf_ids(item)) do
            ids[#ids + 1] = id
        end
    end
    return ids
end

local function leaf_count(node)
    return #M._leaf_ids(node)
end

local function checked_count(node, checked)
    local n = 0
    for _, id in ipairs(M._leaf_ids(node)) do
        if checked[id] then n = n + 1 end
    end
    return n
end

--- Checkbox for a node: "[x]" all descendants active, "[-]" some active,
--- "[ ]" none active (leaves are their own single descendant).
---@param node table
---@param checked table<string, boolean>
---@return string
function M._checkbox(node, checked)
    local total, have = leaf_count(node), checked_count(node, checked)
    if total == 0 or have == 0 then return '[ ]' end
    if have == total then return '[x]' end
    return '[-]'
end

--- Toggle a subtree on/off. Only leaf Ids are stored.
---@param checked table<string, boolean> mutated in place
---@param node table
---@param on boolean
function M._toggle(checked, node, on)
    if is_leaf(node) then
        if node.Id ~= nil then
            if on then
                checked[node.Id] = true
            else
                checked[node.Id] = nil
            end
        end
        return
    end
    for _, item in ipairs(node.Items) do
        M._toggle(checked, item, on)
    end
end

local function is_active(node, checked)
    local total, have = leaf_count(node), checked_count(node, checked)
    return total > 0 and have == total
end

--- Find a project node by literal suffix match on its Command
--- (backslash-safe, e.g. "DentalCADApp.csproj").
---@param doc table
---@param suffix string
---@return table|nil
function M._find_project(doc, suffix)
    if not suffix or suffix == '' then return nil end
    for _, p in ipairs(doc.ProjectArguments or {}) do
        local cmd = p.Command
        if type(cmd) == 'string' and #cmd >= #suffix
            and cmd:sub(-#suffix) == suffix then
            return p
        end
    end
    return nil
end

--- Join the active leaf commands of a project into one command line.
--- Quotes, spaces and backslashes are taken verbatim; a group's
--- Delimiter (when set) joins its active descendants instead of a space.
---@param doc table
---@param checked table<string, boolean>
---@param project table|nil project node; nil = use the whole doc
---@return string
function M._collect_active(doc, checked, project)
    local top = {}
    local function collect(items, delim)
        local sub = {}
        for _, node in ipairs(items) do
            if type(node.Items) == 'table' then
                local d = type(node.Delimiter) == 'string' and node.Delimiter or delim
                local joined = collect(node.Items, d)
                if joined ~= '' then sub[#sub + 1] = joined end
            elseif checked[node.Id] then
                local s = (node.Prefix or '') .. (node.Command or '') .. (node.Postfix or '')
                if s ~= '' then sub[#sub + 1] = s end
            end
        end
        return table.concat(sub, delim)
    end
    if project ~= nil then
        local joined = collect(project.Items or {}, ' ')
        if joined ~= '' then top[#top + 1] = joined end
    else
        for _, p in ipairs(doc.ProjectArguments or {}) do
            local joined = collect(p.Items or {}, ' ')
            if joined ~= '' then top[#top + 1] = joined end
        end
    end
    return table.concat(top, ' ')
end

--- Mirror the active set into DefaultChecked: true on active leaves,
--- key dropped on inactive ones (missing = unchecked for the extension).
---@param doc table
---@param checked table<string, boolean>
function M._sync_default_checked(doc, checked)
    for _, p in ipairs(doc.ProjectArguments or {}) do
        each_item(p.Items or {}, function(node)
            if is_leaf(node) and node.Id ~= nil then
                if checked[node.Id] then
                    node.DefaultChecked = true
                else
                    node.DefaultChecked = nil
                end
            end
        end)
    end
end

--- Generate a random GUID (v4 shape: version nibble 4, variant 8-b).
---@return string
function M._guid()
    if not state.seeded then
        math.randomseed((uv.hrtime() + os.clock() * 1e6) % 2147483647)
        state.seeded = true
    end
    local h4 = function()
        return string.format('%04x', math.random(0, 65535))
    end
    local variant = ({ '8', '9', 'a', 'b' })[math.random(1, 4)]
    return h4() .. h4() .. '-' .. h4() .. '-4' .. h4():sub(2, 4) .. '-'
        .. variant .. h4():sub(2, 4) .. '-' .. h4() .. h4() .. h4()
end

-- ---------------------------------------------------------------------------
-- File io
-- ---------------------------------------------------------------------------

local function read_file(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local text = f:read('*a')
    f:close()
    return text
end

local function write_file(path, text)
    local f = io.open(path, 'wb')
    if not f then return false, 'cannot open ' .. path end
    f:write(text)
    f:close()
    return true
end

local function stat_mtime(path)
    local s = uv.fs_stat(path)
    if not s or not s.mtime then return nil end
    return s.mtime.sec * 1000 + math.floor(s.mtime.nsec / 1000000)
end

--- Sidecar path: "X.args.json" -> "X.args.nvim.json" (fallback: append).
---@param args_path string
---@return string
local function sidecar_path(args_path)
    local p = args_path:gsub('%.args%.json$', '.args.nvim.json')
    if p == args_path then p = args_path .. '.nvim.json' end
    return p
end

local function write_sidecar(args_path, checked)
    local ids = {}
    for id in pairs(checked) do ids[#ids + 1] = id end
    table.sort(ids)
    local body = vim.json.encode({ version = 1, checked = ids })
    return write_file(sidecar_path(args_path), body .. '\n')
end

local function read_sidecar(args_path)
    local text = read_file(sidecar_path(args_path))
    if not text then return {} end
    local ok, obj = pcall(vim.json.decode, text)
    if not ok or type(obj) ~= 'table' or type(obj.checked) ~= 'table' then
        return {}
    end
    local checked = {}
    for _, id in ipairs(obj.checked) do checked[id] = true end
    return checked
end

-- ---------------------------------------------------------------------------
-- Render (pure: doc + checked -> buffer lines + linemap)
-- ---------------------------------------------------------------------------

--- Render the tree. Returns buffer lines and a line map
--- (lnum -> { node, kind, depth, prefix_len }).
---@param doc table
---@param checked table<string, boolean>
---@return string[] lines
---@return table linemap
function M._render(doc, checked)
    local lines, linemap = {}, {}
    -- Control characters cannot go into buffer lines (the real file
    -- contains a stray "\n" entry from the VS extension) — show spaces.
    local function display(node)
        return (tostring(node.Command or '?'):gsub('%c', ' '))
    end
    local function add(text, node, kind, depth, prefix_len)
        lines[#lines + 1] = text
        linemap[#lines] = { node = node, kind = kind, depth = depth, prefix_len = prefix_len }
    end
    for _, project in ipairs(doc.ProjectArguments or {}) do
        local cmd = display(project)
        add(cmd, project, 'project', 0, #cmd)
        local function render_items(items, depth)
            local indent = string.rep('  ', depth)
            for _, node in ipairs(items) do
                if type(node.Items) == 'table' then
                    local text = indent .. M._checkbox(node, checked) .. ' ' .. display(node)
                    add(text, node, 'group', depth, #indent + 4)
                    render_items(node.Items, depth + 1)
                else
                    local active = node.Id ~= nil and checked[node.Id] == true
                    local box = active and '[x]' or '[ ]'
                    local text = indent .. box .. ' ' .. display(node)
                    add(text, node, 'leaf', depth, #indent + 4)
                end
            end
        end
        render_items(project.Items or {}, 1)
    end
    return lines, linemap
end

-- ---------------------------------------------------------------------------
-- Store: load / save with sidecar and mtime guard
-- ---------------------------------------------------------------------------

--- True when args.json changed on disk since load / our last write.
---@return boolean
function M._mtime_changed()
    if not state.mtime then return false end
    local disk = stat_mtime(config.args_file)
    return disk ~= nil and disk ~= state.mtime
end

--- Load args.json + sidecar from disk into the model.
---@return boolean ok
---@return string|nil error
function M.load()
    local text = read_file(config.args_file)
    if not text then
        return false, 'cannot read ' .. config.args_file
    end
    local doc, err = M._parse(text)
    if not doc then
        return false, 'parse error in ' .. config.args_file .. ': ' .. tostring(err)
    end
    state.doc = doc
    state.checked = read_sidecar(config.args_file)
    state.mtime = stat_mtime(config.args_file)
    return true
end

local function ensure_loaded()
    if state.doc then return true end
    local ok, err = M.load()
    if not ok then
        vim.notify('SmartArgs: ' .. tostring(err), vim.log.levels.ERROR)
    end
    return ok
end

-- Sync editable command text from the buffer back into the model.
-- Only lines whose prefix (indent + checkbox) is unchanged are synced;
-- manually inserted/deleted lines make the whole text sync unreliable,
-- so the flag set by the TextChanged autocmd skips it entirely.
local function sync_buffer_text()
    if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then return end
    local lines = vim.api.nvim_buf_get_lines(state.buf, 0, -1, false)
    if #lines ~= #state.linemap or state.structural then
        if state.structural then
            vim.notify('SmartArgs: manual line edits detected — only toggles/add/delete '
                .. 'change the tree; typed lines were ignored', vim.log.levels.WARN)
        end
        return
    end
    local skipped = 0
    for lnum, entry in ipairs(state.linemap) do
        if entry.kind ~= 'project' then
            local line = lines[lnum]
            local indent = string.rep('  ', entry.depth)
            local box = M._checkbox(entry.node, state.checked)
            local prefix = indent .. box .. ' '
            if line:sub(1, #prefix) == prefix then
                entry.node.Command = line:sub(entry.prefix_len + 1)
            else
                skipped = skipped + 1
            end
        end
    end
    if skipped > 0 then
        vim.notify(('SmartArgs: %d line(s) had edited prefixes and were skipped')
            :format(skipped), vim.log.levels.WARN)
    end
end

--- Save the model to args.json (+ sidecar). Refuses when the file changed
--- on disk since load (the VS extension rewrites it spontaneously).
---@return boolean ok
---@return string|nil error
function M.save()
    if not state.doc then return false, 'nothing loaded' end
    if M._mtime_changed() then
        vim.notify('SmartArgs: ' .. config.args_file
            .. ' changed on disk — save refused (press R to reload)', vim.log.levels.ERROR)
        return false, 'mtime changed'
    end
    sync_buffer_text()
    if config.sync_default_checked then
        M._sync_default_checked(state.doc, state.checked)
    end
    local ok, err = write_file(config.args_file, M._serialize(state.doc))
    if not ok then
        vim.notify('SmartArgs: write failed: ' .. tostring(err), vim.log.levels.ERROR)
        return false, err
    end
    write_sidecar(config.args_file, state.checked)
    state.mtime = stat_mtime(config.args_file)
    state.structural = false
    if state.buf and vim.api.nvim_buf_is_valid(state.buf) then
        vim.bo[state.buf].modified = false
    end
    if config.apply_on_save then M.apply() end
    vim.notify('SmartArgs: saved ' .. config.args_file)
    return true
end

--- Reload the model from disk, discarding buffer edits.
function M.reload()
    local ok, err = M.load()
    if not ok then
        vim.notify('SmartArgs: ' .. tostring(err), vim.log.levels.ERROR)
        return
    end
    state.structural = false
    M._rerender()
    vim.notify('SmartArgs: reloaded from disk')
end

-- ---------------------------------------------------------------------------
-- Float UI
-- ---------------------------------------------------------------------------

-- Fold expression: a fold starts at a line whose next line is deeper.
-- Folds end implicitly where the level drops, so plain depth numbers
-- suffice (same protocol nvim-treesitter uses).
function M._foldlevel(lnum)
    local entry = state.linemap[lnum]
    local next_entry = state.linemap[lnum + 1]
    local depth = entry and entry.depth or 0
    local next_depth = next_entry and next_entry.depth or 0
    if next_depth > depth then
        return '>' .. next_depth
    end
    return depth
end

-- Highlight one rendered line: checkbox by checked state, text by kind.
local function highlight_line(lnum, entry)
    local line = vim.api.nvim_buf_get_lines(state.buf, lnum - 1, lnum, false)[1] or ''
    if entry.kind == 'project' then
        vim.api.nvim_buf_add_highlight(state.buf, state.ns,
            'SmartArgsProject', lnum - 1, 0, -1)
        return
    end
    local box = M._checkbox(entry.node, state.checked)
    local box_hl = box == '[x]' and 'SmartArgsChecked'
        or box == '[-]' and 'SmartArgsPartial' or 'SmartArgsUnchecked'
    vim.api.nvim_buf_add_highlight(state.buf, state.ns, box_hl, lnum - 1, 0, entry.prefix_len)
    local text_hl = entry.kind == 'group' and 'SmartArgsGroup'
        or (box == '[x]' and 'SmartArgsChecked' or 'SmartArgsUnchecked')
    vim.api.nvim_buf_add_highlight(state.buf, state.ns, text_hl, lnum - 1,
        entry.prefix_len, #line)
end

--- Re-render the buffer from the model, restoring the cursor on the
--- same node (matched by Id).
function M._rerender()
    if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then return end
    local lnum = vim.api.nvim_win_get_cursor(state.win)[1]
    local current = state.linemap[lnum]
    local current_id = current and current.node.Id or nil

    local lines, linemap = M._render(state.doc, state.checked)
    state.rendering = true
    vim.bo[state.buf].modifiable = true
    vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
    state.rendering = false
    state.linemap = linemap
    state.structural = false

    if not state.ns then state.ns = vim.api.nvim_create_namespace('lars-smartargs') end
    vim.api.nvim_buf_clear_namespace(state.buf, state.ns, 0, -1)
    for i, entry in ipairs(linemap) do
        highlight_line(i, entry)
    end

    -- restore cursor on the same node
    if current_id then
        for i, entry in ipairs(linemap) do
            if entry.node.Id == current_id then
                vim.api.nvim_win_set_cursor(state.win, { i, 0 })
                break
            end
        end
    end
    vim.bo[state.buf].modified = false
end

local function define_buffer_maps(buf)
    local opts = { buffer = buf, silent = true }
    vim.keymap.set('n', '<CR>', function() M.toggle_node() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: toggle entry/group' }))
    vim.keymap.set('n', 'a', function() M.add_entry() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: add entry' }))
    vim.keymap.set('n', 'A', function() M.add_group() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: add group' }))
    vim.keymap.set('n', 'd', function() M.delete_node() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: delete entry/group' }))
    vim.keymap.set('n', 's', function() M.save() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: save args.json' }))
    vim.keymap.set('n', 'p', function() M.apply() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: apply to launchSettings.json' }))
    vim.keymap.set('n', 'y', function() M.yank() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: yank joined command line' }))
    vim.keymap.set('n', 'R', function() M.reload() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: reload from disk' }))
    vim.keymap.set('n', 'q', function() M.close() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: close' }))
    vim.keymap.set('n', '<Esc>', function() M.close() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: close' }))
    vim.keymap.set('n', '?', function() M.show_help() end,
        vim.tbl_extend('force', opts, { desc = 'SmartArgs: help' }))
end

local function open_float()
    local lines = M._render(state.doc, state.checked)
    local width = math.min(vim.o.columns - 8, math.floor(vim.o.columns * 0.7))
    local height = math.min(#lines, math.floor(vim.o.lines * 0.8))
    width = math.max(width, 40)
    height = math.max(height, 10)
    local buf = vim.api.nvim_create_buf(false, true)
    local win = vim.api.nvim_open_win(buf, true, {
        relative = 'editor',
        width = width,
        height = height,
        row = math.floor((vim.o.lines - height) / 2),
        col = math.floor((vim.o.columns - width) / 2),
        border = 'rounded',
        style = 'minimal',
        title = ' SmartArgs ',
        title_pos = 'center',
    })
    state.buf, state.win = buf, win

    vim.bo[buf].buftype = 'acwrite'
    vim.bo[buf].bufhidden = 'wipe'
    vim.bo[buf].swapfile = false
    vim.bo[buf].buflisted = false
    vim.bo[buf].filetype = 'smartargs'
    vim.wo[win].foldcolumn = '1'
    vim.wo[win].foldmethod = 'expr'
    vim.wo[win].foldexpr = "v:lua.require('lars.smartargs')._foldlevel(v:lnum)"
    vim.wo[win].cursorline = true

    vim.api.nvim_create_autocmd('BufWriteCmd', {
        buffer = buf,
        callback = function() M.save() end,
    })
    vim.api.nvim_create_autocmd('TextChanged', {
        buffer = buf,
        callback = function()
            if state.rendering then return end
            if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then return end
            local n = #vim.api.nvim_buf_get_lines(state.buf, 0, -1, false)
            if n ~= #state.linemap then state.structural = true end
        end,
    })
    vim.api.nvim_create_autocmd('BufWipeout', {
        buffer = buf,
        callback = function()
            state.buf, state.win = nil, nil
        end,
    })

    define_buffer_maps(buf)
    M._rerender()
    return buf, win
end

--- Open the SmartArgs tree float.
function M.open()
    if state.win and vim.api.nvim_win_is_valid(state.win) then
        vim.api.nvim_set_current_win(state.win)
        return
    end
    if not ensure_loaded() then return end
    if M._mtime_changed() then
        vim.schedule(function()
            vim.ui.select({ 'Reload from disk', 'Keep buffer state' },
                { prompt = 'SmartArgs: args.json changed on disk' },
                function(choice)
                    if choice == 'Reload from disk' then M.reload() end
                end)
        end)
    end
    open_float()
end

--- Close the float (buffer is wiped via bufhidden).
function M.close()
    if state.win and vim.api.nvim_win_is_valid(state.win) then
        vim.api.nvim_win_close(state.win, true)
    end
    state.buf, state.win = nil, nil
end

--- One-line keymap help (via notification).
function M.show_help()
    vim.notify(('SmartArgs keys — %s'):format(
        '<CR> toggle · a add entry · A add group · d delete · s save · '
        .. 'p apply · y yank · R reload · q close'), vim.log.levels.INFO)
end

-- ---------------------------------------------------------------------------
-- Buffer actions
-- ---------------------------------------------------------------------------

local function current_entry()
    if not (state.win and vim.api.nvim_win_is_valid(state.win)) then return nil end
    local lnum = vim.api.nvim_win_get_cursor(state.win)[1]
    return state.linemap[lnum], lnum
end

-- Find the items array containing node and the index within it.
-- Returns nil when node is a project (top level) or unknown.
local function find_container(items, node)
    for i, item in ipairs(items) do
        if item == node then return items, i end
    end
    for _, item in ipairs(items) do
        if type(item.Items) == 'table' then
            local found = find_container(item.Items, node)
            if found then return found end
        end
    end
    return nil
end

local function insertion_point()
    local entry = current_entry()
    if not entry then return nil end
    local node = entry.node
    if entry.kind == 'project' then
        if type(node.Items) ~= 'table' then node.Items = {} end
        return node.Items, 1
    end
    for _, p in ipairs(state.doc.ProjectArguments) do
        if type(p.Items) == 'table' then
            local container, index = find_container(p.Items, node)
            if container then return container, index + 1 end
        end
    end
    return nil
end

local function rerender_and_focus(node, insert_mode)
    M._rerender()
    for i, entry in ipairs(state.linemap) do
        if entry.node == node then
            vim.api.nvim_win_set_cursor(state.win, { i, 0 })
            break
        end
    end
    if insert_mode then vim.cmd('startinsert!') end
end

--- Add a new argument entry after the current one (into the current
--- group, or the first position of the project when on a project line).
function M.add_entry()
    if not ensure_loaded() then return end
    local container, index = insertion_point()
    if not container then
        vim.notify('SmartArgs: cannot insert here', vim.log.levels.WARN)
        return
    end
    local node = { Id = M._guid(), Command = '' }
    table.insert(container, index, node)
    rerender_and_focus(node, true)
end

--- Add a new group after the current entry (name via vim.ui.input).
function M.add_group()
    if not ensure_loaded() then return end
    local container, index = insertion_point()
    if not container then
        vim.notify('SmartArgs: cannot insert here', vim.log.levels.WARN)
        return
    end
    vim.ui.input({ prompt = 'SmartArgs group name: ' }, function(name)
        if not name or name == '' then return end
        if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then return end
        local node = { Id = M._guid(), Command = name, Items = {} }
        table.insert(container, index, node)
        rerender_and_focus(node, false)
    end)
end

--- Delete the current entry (groups ask for confirmation; projects are
--- managed by the VS extension and cannot be deleted here).
function M.delete_node()
    local entry = current_entry()
    if not entry then return end
    if entry.kind == 'project' then
        vim.notify('SmartArgs: projects cannot be deleted here', vim.log.levels.WARN)
        return
    end
    local node = entry.node
    local function do_delete()
        local container, index
        for _, p in ipairs(state.doc.ProjectArguments) do
            if type(p.Items) == 'table' then
                container, index = find_container(p.Items, node)
                if container then break end
            end
        end
        if not container then return end
        table.remove(container, index)
        M._toggle(state.checked, node, false) -- drop descendant guids
        M._rerender()
        vim.notify('SmartArgs: deleted "' .. tostring(node.Command or '?') .. '"')
    end
    if entry.kind == 'group' then
        local name = tostring(node.Command or '?')
        vim.ui.select({ 'Delete', 'Cancel' },
            { prompt = 'SmartArgs: delete group "' .. name .. '" with all entries?' },
            function(choice)
                if choice == 'Delete'
                    and state.buf and vim.api.nvim_buf_is_valid(state.buf) then
                    do_delete()
                end
            end)
    else
        do_delete()
    end
end

--- Toggle the current node (leaf: itself; group/project: whole subtree).
function M.toggle_node()
    local entry = current_entry()
    if not entry then return end
    local on = not is_active(entry.node, state.checked)
    M._toggle(state.checked, entry.node, on)
    M._rerender()
end

-- ---------------------------------------------------------------------------
-- Apply / yank
-- ---------------------------------------------------------------------------

-- Recursively search for a file by exact name below `dir`, skipping
-- build/cache directories (same approach as lars.alternate — fast
-- libuv scandir instead of globpath, which can freeze on Windows).
local skip_dirs = {
    obj = true, bin = true, ['.git'] = true,
    node_modules = true, ['.vs'] = true, ['.claude'] = true,
    packages = true, artifacts = true, TestResults = true, coverage = true,
}

local function find_file_below(dir, name)
    local function search(path)
        local handle = uv.fs_scandir(path)
        if not handle then return nil end
        local subdirs = {}
        while true do
            local entry, typ = uv.fs_scandir_next(handle)
            if not entry then break end
            if typ == 'file' and entry == name then
                return path .. '/' .. entry
            elseif typ == 'directory' and not skip_dirs[entry] then
                subdirs[#subdirs + 1] = path .. '/' .. entry
            end
        end
        for _, sub in ipairs(subdirs) do
            local result = search(sub)
            if result then return result end
        end
        return nil
    end
    return search(dir)
end

--- Locate the solution file below the working directory.
---@return string|nil absolute path with forward slashes
function M._find_sln()
    return find_file_below(vim.fn.getcwd(), config.sln_name)
end

--- Write the joined command line into launchSettings.json as
--- profiles.<profile>.commandLineArgs, preserving sibling fields
--- (commandName, debugEngines, ...). Creates a minimal file when missing.
---@param path string launchSettings.json path
---@param profile string profile key, e.g. "DentalCADApp"
---@param cmdline string joined arguments
---@return boolean ok
---@return string|nil error
function M._apply_launchsettings(path, profile, cmdline)
    local raw = read_file(path) or ''
    local eol = raw:find('\r\n') and '\r\n' or '\n'
    local doc = {}
    if raw ~= '' then
        local ok, obj = pcall(vim.json.decode, raw)
        if not ok then
            return false, 'parse error in ' .. path .. ': ' .. tostring(obj)
        end
        doc = obj
    end
    local profiles = doc.profiles
    if type(profiles) ~= 'table' then
        profiles = {}
        doc.profiles = profiles
    end
    local prof = profiles[profile]
    if type(prof) ~= 'table' then prof = { commandName = 'Project' } end
    prof.commandLineArgs = cmdline
    profiles[profile] = prof

    vim.fn.mkdir(vim.fs.dirname(path), 'p')
    write_file(path, encode_launchsettings(doc, eol))
    return true
end

--- Apply the active args of the configured project to launchSettings.json.
function M.apply()
    if not ensure_loaded() then return end
    local project = M._find_project(state.doc, config.apply_project)
    if not project then
        vim.notify('SmartArgs: project not found: ' .. config.apply_project,
            vim.log.levels.ERROR)
        return
    end
    local sln = M._find_sln()
    if not sln then
        vim.notify('SmartArgs: ' .. config.sln_name .. ' not found below '
            .. vim.fn.getcwd(), vim.log.levels.ERROR)
        return
    end
    local cmd = tostring(project.Command or '')
    -- "DentalCADApp\DentalCADApp.csproj" -> "DentalCADApp"
    local dir = cmd:match('^(.-)[\\/]([^\\/]+)$')
    if not dir or dir == '' then
        vim.notify('SmartArgs: cannot derive project folder from "' .. cmd .. '"',
            vim.log.levels.ERROR)
        return
    end
    local sln_dir = vim.fs.dirname(sln)
    local ls_path = sln_dir .. '/' .. dir .. '/Properties/launchSettings.json'
    local cmdline = M._collect_active(state.doc, state.checked, project)
    local ok, err = M._apply_launchsettings(ls_path, config.apply_profile, cmdline)
    if not ok then
        vim.notify('SmartArgs: ' .. tostring(err), vim.log.levels.ERROR)
        return
    end
    vim.notify(('SmartArgs: %s -> %s'):format(
        #cmdline > 0 and cmdline or '(no active args)', ls_path), vim.log.levels.INFO)
end

--- Yank the joined command line of the configured project.
function M.yank()
    if not ensure_loaded() then return end
    local project = M._find_project(state.doc, config.apply_project)
    if not project then
        vim.notify('SmartArgs: project not found: ' .. config.apply_project,
            vim.log.levels.ERROR)
        return
    end
    local cmdline = M._collect_active(state.doc, state.checked, project)
    vim.fn.setreg('+', cmdline)
    vim.fn.setreg('"', cmdline)
    vim.notify('SmartArgs: yanked ' .. (cmdline ~= '' and cmdline or '(empty)'))
end

-- ---------------------------------------------------------------------------
-- Setup
-- ---------------------------------------------------------------------------

local function define_highlights()
    vim.api.nvim_set_hl(0, 'SmartArgsProject', { link = 'Directory' })
    vim.api.nvim_set_hl(0, 'SmartArgsGroup', { link = 'MoreMsg' })
    vim.api.nvim_set_hl(0, 'SmartArgsChecked', { link = 'DiagnosticOk' })
    vim.api.nvim_set_hl(0, 'SmartArgsUnchecked', { link = 'Comment' })
    vim.api.nvim_set_hl(0, 'SmartArgsPartial', { link = 'DiagnosticWarn' })
end

--- Configure the module and register commands + the <leader>aa keymap.
--- No file I/O happens here (loading is deferred to open()/apply()).
---@param opts? table
function M.setup(opts)
    config = vim.tbl_deep_extend('force', defaults, opts or {})
    if not config.args_file then
        -- Not configured on this PC (no smartargs block in lua/lars/local.lua):
        -- stay completely inert — no commands, no keymap.
        return
    end
    define_highlights()

    vim.api.nvim_create_user_command('SmartArgs', function() M.open() end,
        { desc = 'Open the SmartArgs argument tree' })
    vim.api.nvim_create_user_command('SmartArgsYank', function() M.yank() end,
        { desc = 'Yank the joined active command line args' })
    vim.api.nvim_create_user_command('SmartArgsApply', function() M.apply() end,
        { desc = 'Write active args into launchSettings.json' })

    vim.keymap.set('n', '<leader>aa', '<cmd>SmartArgs<cr>',
        { desc = 'SmartArgs argument tree' })
end

-- Test-only access to the runtime state.
function M._state()
    return state
end

--- Test helper: inject a model without file I/O.
function M._set_state(doc, checked)
    state.doc = doc
    state.checked = checked or {}
    state.linemap = {}
end

return M
