-- Tier 3: Behavioral tests — feed keystrokes and verify buffer/editor state
local h = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

describe("behavior", function()
    before_each(function()
        -- Start with a clean scratch buffer
        vim.cmd("enew!")
        vim.bo.buftype = "nofile"
    end)

    describe("yank to clipboard", function()
        it("<leader>y yanks to system clipboard", function()
            h.set_buf_lines({ "hello world" })
            -- Select the line in visual mode and yank to clipboard
            h.feed("ggV")
            h.feed(" y") -- <leader>y
            vim.cmd("normal! \\<Esc>")

            local clipboard = vim.fn.getreg("*")
            assert.is_not_nil(clipboard:find("hello world"), "clipboard should contain yanked text")
        end)
    end)

    -- getqflist() returns the items as a bare List on some Neovim versions
    -- and as { items = ..., title = ... } on others — normalize both.
    local function qf_items()
        local l = vim.fn.getqflist()
        return type(l.items) == "table" and l.items or l
    end

    describe("quickfix navigation", function()
        it("<leader>n moves to next quickfix item", function()
            -- Create two temp files with content so quickfix entries are valid
            local f1 = vim.fn.tempname() .. ".txt"
            local f2 = vim.fn.tempname() .. ".txt"
            vim.fn.writefile({"line one"}, f1)
            vim.fn.writefile({"line two"}, f2)

            vim.fn.setqflist({
                { filename = f1, lnum = 1, text = "first" },
                { filename = f2, lnum = 1, text = "second" },
            })
            vim.cmd("cfirst")
            local before = vim.fn.expand("%:p")

            h.feed(" n") -- <leader>n = :cnext
            vim.cmd("redraw")

            local after = vim.fn.expand("%:p")
            assert.are_not.equals(before, after, "cursor should have moved to next quickfix entry")

            -- Cleanup
            vim.fn.delete(f1)
            vim.fn.delete(f2)
        end)

        it("<leader>cd deletes the current quickfix item and jumps to next", function()
            local f1 = vim.fn.tempname() .. ".txt"
            local f2 = vim.fn.tempname() .. ".txt"
            local f3 = vim.fn.tempname() .. ".txt"
            vim.fn.writefile({"line one"}, f1)
            vim.fn.writefile({"line two"}, f2)
            vim.fn.writefile({"line three"}, f3)

            vim.fn.setqflist({
                { filename = f1, lnum = 1, text = "first" },
                { filename = f2, lnum = 1, text = "second" },
                { filename = f3, lnum = 1, col = 4, text = "third" },
            })
            vim.cmd("copen")
            local qf_win
            for _, w in ipairs(vim.api.nvim_list_wins()) do
                if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "qf" then
                    qf_win = w
                end
            end
            assert.is_not_nil(qf_win, "quickfix window should be open")
            vim.api.nvim_win_set_cursor(qf_win, { 2, 0 })

            h.feed(" cd") -- <leader>cd
            vim.cmd("redraw")

            local items = qf_items()
            assert.equals(2, #items, "list should have 2 items after deleting the 2nd")
            assert.equals("first", items[1].text, "first entry should be unchanged")
            assert.equals("third", items[2].text, "third entry should have slid into second slot")

            -- jumped to the item that slid into the deleted slot
            assert.equals(f3, vim.fn.expand("%:p"), "should now be in the next item's file")
            assert.equals(1, vim.fn.line("."), "cursor should be on the item's line")
            assert.equals(4, vim.fn.col("."), "cursor should be on the item's column")

            -- coming back to the list keeps the cursor on the jumped-to entry
            vim.cmd("cclose")
            vim.cmd("cwindow")
            assert.equals(2, vim.fn.line("."), "list cursor should be on the jumped-to entry")
            vim.cmd("cclose")
            vim.fn.delete(f1)
            vim.fn.delete(f2)
            vim.fn.delete(f3)
        end)
    end)

    describe("help in floating window", function()
        it(":help opens in a float, not a split", function()
            vim.cmd("silent help")
            vim.cmd("redraw")
            local win = vim.api.nvim_get_current_win()
            local cfg = vim.api.nvim_win_get_config(win)
            assert.equals("help", vim.bo.buftype, "current buffer should be a help buffer")
            assert.are_not.equals("", cfg.relative, "help window should be floating (relative != '')")
            vim.cmd("close")
        end)

        it("reopening an existing help buffer still floats (not a split)", function()
            -- First open creates the help buffer and floats it.
            vim.cmd("silent help help")
            vim.cmd("redraw")
            -- Close the float; the help buffer stays loaded in the buffer list.
            vim.cmd("close")

            -- Second open reuses the existing help buffer. FileType won't fire
            -- again, so this previously landed in a plain split.
            vim.cmd("silent help help")
            vim.cmd("redraw")
            local win = vim.api.nvim_get_current_win()
            local cfg = vim.api.nvim_win_get_config(win)
            assert.equals("help", vim.bo.buftype, "current buffer should be a help buffer")
            assert.are_not.equals("", cfg.relative, "reopened help window should be floating (relative != '')")
            vim.cmd("close")
        end)
    end)

    describe("scroll centering", function()
        it("<C-d> scrolls down with zz (cursor moves from line 1)", function()
            -- Create a tall buffer (100 lines)
            local lines = {}
            for i = 1, 100 do
                lines[i] = "line " .. i
            end
            h.set_buf_lines(lines)

            -- Start at line 1
            vim.cmd("normal! gg")
            local before = vim.fn.line(".")
            assert.equals(1, before, "should start at line 1")

            -- <C-d>zz scrolls down — cursor should move past line 1
            -- Use normal (not normal!) to trigger the mapped <C-d> → <C-d>zz
            vim.cmd([[execute "normal \<C-d>"]])
            vim.cmd("redraw")

            local after = vim.fn.line(".")
            assert.is_true(after > 1, "cursor should have moved down from line 1, now at " .. after)
        end)
    end)
end)
