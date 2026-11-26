local M = {}

local function file_identity(bufnr)
    if not vim.api.nvim_buf_is_valid(bufnr) then
        return nil
    end

    local name = vim.api.nvim_buf_get_name(bufnr)
    if name == "" then
        return "buffer:" .. bufnr
    end

    if name:match("^%w+://") then
        return name
    end

    local absolute = vim.fn.fnamemodify(name, ":p")
    local realpath = vim.loop.fs_realpath(absolute)
    return (realpath or absolute):gsub("\\\\", "/")
end

local function native_jump(key)
    local keys = vim.api.nvim_replace_termcodes(key, true, false, true)
    vim.api.nvim_feedkeys(keys, "nx", false)
end

local function destination_index(entries, current, origin, direction)
    local index = current + 1
    local step = direction == "older" and -1 or 1

    while true do
        index = index + step
        if index < 1 or index > #entries then
            return nil
        end

        local entry = entries[index]
        if entry and file_identity(entry.bufnr) ~= origin then
            return index
        end
    end
end

local function navigate(direction, key)
    local origin = file_identity(vim.api.nvim_get_current_buf())
    if not origin then
        return
    end

    local entries, current = vim.fn.getjumplist()
    if type(entries) ~= "table" or type(current) ~= "number" then
        return
    end

    local target = destination_index(entries, current, origin, direction)
    if not target then
        return
    end

    local distance = math.abs(target - (current + 1))
    for _ = 1, distance do
        native_jump(key)
    end
end

function M.older()
    navigate("older", "<C-o>")
end

function M.newer()
    navigate("newer", "<C-i>")
end

return M
