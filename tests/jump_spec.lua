local jump = require("lars.jump")

describe("cross-file jumplist navigation", function()
    local original_getjumplist
    local original_feedkeys
    local entries
    local current
    local fed

    before_each(function()
        entries = {}
        current = 0
        fed = {}
        original_getjumplist = vim.fn.getjumplist
        original_feedkeys = vim.api.nvim_feedkeys
        vim.fn.getjumplist = function()
            return entries, current
        end
        vim.api.nvim_feedkeys = function(keys)
            table.insert(fed, keys)
        end
    end)

    after_each(function()
        vim.fn.getjumplist = original_getjumplist
        vim.api.nvim_feedkeys = original_feedkeys
    end)

    local function buffer(name)
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(buf, vim.fn.tempname() .. name)
        return buf
    end

    it("older skips same-file entries", function()
        local origin = buffer("-origin.lua")
        local other = buffer("-other.lua")
        vim.api.nvim_set_current_buf(origin)
        entries = {
            { bufnr = other },
            { bufnr = origin },
            { bufnr = origin },
            { bufnr = origin },
        }
        current = 3

        jump.older()

        assert.equals(3, #fed)
        assert.equals(3, current)
    end)

    it("newer skips same-file entries", function()
        local origin = buffer("-origin.lua")
        local other = buffer("-other.lua")
        vim.api.nvim_set_current_buf(origin)
        entries = {
            { bufnr = origin },
            { bufnr = origin },
            { bufnr = origin },
            { bufnr = other },
        }
        current = 0

        jump.newer()

        assert.equals(3, #fed)
    end)

    it("does nothing when no cross-file destination exists", function()
        local origin = buffer("-origin.lua")
        vim.api.nvim_set_current_buf(origin)
        entries = {
            { bufnr = origin },
            { bufnr = origin },
        }
        current = 1

        jump.older()
        jump.newer()

        assert.equals(0, #fed)
    end)
end)
