-- Tier 1: Verify all global keymaps from lua/lars/keymap.lua are registered
local h = dofile(vim.fn.stdpath("config") .. "/tests/helpers.lua")

describe("global keymaps", function()
    -- Normal mode keymaps
    describe("normal mode", function()
        it("scroll down one line <C-e>", function()
            local km = h.find_keymap("n", "<C-e>")
            assert.is_not_nil(km, "<C-e> not found")
            assert.is_not_nil(km.desc:lower():find("scroll down"), "desc missing 'scroll down'")
        end)

        it("scroll up one line <C-y>", function()
            local km = h.find_keymap("n", "<C-y>")
            assert.is_not_nil(km, "<C-y> not found")
            assert.is_not_nil(km.desc:lower():find("scroll up"), "desc missing 'scroll up'")
        end)

        it("scroll down half page <C-d>", function()
            local km = h.find_keymap("n", "<C-d>")
            assert.is_not_nil(km, "<C-d> not found")
            assert.is_not_nil(km.desc:lower():find("scroll down"), "desc missing 'scroll down'")
        end)

        it("scroll up half page <C-u>", function()
            local km = h.find_keymap("n", "<C-u>")
            assert.is_not_nil(km, "<C-u> not found")
            assert.is_not_nil(km.desc:lower():find("scroll up"), "desc missing 'scroll up'")
        end)

        it("scroll down full page <C-f>", function()
            local km = h.find_keymap("n", "<C-f>")
            assert.is_not_nil(km, "<C-f> not found")
            assert.is_not_nil(km.desc:lower():find("scroll down"), "desc missing 'scroll down'")
        end)

        it("scroll up full page <C-b>", function()
            local km = h.find_keymap("n", "<C-b>")
            assert.is_not_nil(km, "<C-b> not found")
            assert.is_not_nil(km.desc:lower():find("scroll up"), "desc missing 'scroll up'")
        end)

        it("older cross-file jumplist position <C-S-O>", function()
            local km = h.find_keymap("n", "<C-S-O>")
            assert.is_not_nil(km, "<C-S-O> not found")
            assert.is_not_nil(km.desc:lower():find("older"), "desc missing 'older'")
        end)

        it("newer cross-file jumplist position <C-S-I>", function()
            local km = h.find_keymap("n", "<C-S-I>")
            assert.is_not_nil(km, "<C-S-I> not found")
            assert.is_not_nil(km.desc:lower():find("newer"), "desc missing 'newer'")
        end)

        it("next quickfix <leader>n", function()
            local km = h.find_keymap("n", "<leader>n")
            assert.is_not_nil(km, "<leader>n not found")
            assert.is_not_nil(km.desc:lower():find("next quickfix"), "desc missing 'next quickfix'")
        end)

        it("previous quickfix <leader>N", function()
            local km = h.find_keymap("n", "<leader>N")
            assert.is_not_nil(km, "<leader>N not found")
            assert.is_not_nil(km.desc:lower():find("previous quickfix"), "desc missing 'previous quickfix'")
        end)

        it("close quickfix <leader>cc", function()
            local km = h.find_keymap("n", "<leader>cc")
            assert.is_not_nil(km, "<leader>cc not found")
            assert.is_not_nil(km.desc:lower():find("close quickfix"), "desc missing 'close quickfix'")
        end)

        it("delete quickfix item <leader>cd", function()
            local km = h.find_keymap("n", "<leader>cd")
            assert.is_not_nil(km, "<leader>cd not found")
            assert.is_not_nil(km.desc:lower():find("delete"), "desc missing 'delete'")
            assert.is_not_nil(km.desc:lower():find("quickfix"), "desc missing 'quickfix'")
        end)

        it("reload claude code review <leader>cr", function()
            local km = h.find_keymap("n", "<leader>cr")
            assert.is_not_nil(km, "<leader>cr not found")
            assert.is_not_nil(km.desc:lower():find("claude"), "desc missing 'claude'")
        end)

        it("yank to clipboard <leader>y", function()
            local km = h.find_keymap("n", "<leader>y")
            assert.is_not_nil(km, "<leader>y not found")
            assert.is_not_nil(km.desc:lower():find("yank to system"), "desc missing 'yank to system'")
        end)

        it("paste from clipboard <leader>p", function()
            local km = h.find_keymap("n", "<leader>p")
            assert.is_not_nil(km, "<leader>p not found")
            assert.is_not_nil(km.desc:lower():find("paste from system"), "desc missing 'paste from system'")
        end)

        it("paste and re-indent p", function()
            local km = h.find_keymap("n", "p")
            assert.is_not_nil(km, "p not found")
            assert.is_not_nil(km.desc:lower():find("paste and re%-indent"), "desc missing 'paste and re-indent'")
        end)

        it("alternate test/source <leader>jt", function()
            local km = h.find_keymap("n", "<leader>jt")
            assert.is_not_nil(km, "<leader>jt not found")
            assert.is_not_nil(km.desc:lower():find("test"), "desc missing 'test'")
        end)

        it("alternate view/viewmodel <leader>jv", function()
            local km = h.find_keymap("n", "<leader>jv")
            assert.is_not_nil(km, "<leader>jv not found")
            assert.is_not_nil(km.desc:lower():find("view"), "desc missing 'view'")
        end)

        it("alternate header/source <leader>jh", function()
            local km = h.find_keymap("n", "<leader>jh")
            assert.is_not_nil(km, "<leader>jh not found")
            assert.is_not_nil(km.desc:lower():find("header"), "desc missing 'header'")
        end)

        it("alternate interface <leader>ji", function()
            local km = h.find_keymap("n", "<leader>ji")
            assert.is_not_nil(km, "<leader>ji not found")
            assert.is_not_nil(km.desc:lower():find("interface"), "desc missing 'interface'")
        end)

        it("alternate xaml/codebehind <leader>jx", function()
            local km = h.find_keymap("n", "<leader>jx")
            assert.is_not_nil(km, "<leader>jx not found")
            assert.is_not_nil(km.desc:lower():find("xaml"), "desc missing 'xaml'")
        end)

        it("alternate base class <leader>jb", function()
            local km = h.find_keymap("n", "<leader>jb")
            assert.is_not_nil(km, "<leader>jb not found")
            assert.is_not_nil(km.desc:lower():find("base class"), "desc missing 'base class'")
        end)

        it("clear search highlight <Esc>", function()
            local km = h.find_keymap("n", "<Esc>")
            assert.is_not_nil(km, "<Esc> not found")
            assert.is_not_nil(km.desc:lower():find("search highlight"), "desc missing 'search highlight'")
        end)
    end)

    -- Fold keymaps (discoverable via <leader>fk)
    describe("fold commands", function()
        local fold_keys = {
            { "za", "toggle fold" },
            { "zc", "close fold" },
            { "zo", "open fold" },
            { "zM", "close all" },
            { "zR", "open all" },
            { "zm", "fold more" },
            { "zr", "fold less" },
        }
        for _, fk in ipairs(fold_keys) do
            it("fold " .. fk[1], function()
                local km = h.find_keymap("n", fk[1])
                assert.is_not_nil(km, fk[1] .. " not found")
                assert.is_not_nil(km.desc:lower():find(fk[2]), "desc missing '" .. fk[2] .. "'")
            end)
        end
    end)

    -- Tab page navigation
    describe("tab page navigation", function()
        it("previous tab page <C-S-H>", function()
            local km = h.find_keymap("n", "<C-S-H>")
            assert.is_not_nil(km, "<C-S-H> not found")
            assert.is_not_nil(km.desc:lower():find("previous"), "desc missing 'previous'")
            assert.is_not_nil(km.desc:lower():find("tab"), "desc missing 'tab'")
        end)

        it("next tab page <C-S-L>", function()
            local km = h.find_keymap("n", "<C-S-L>")
            assert.is_not_nil(km, "<C-S-L> not found")
            assert.is_not_nil(km.desc:lower():find("next"), "desc missing 'next'")
            assert.is_not_nil(km.desc:lower():find("tab"), "desc missing 'tab'")
        end)

        it("close tab page <C-S-Q>", function()
            local km = h.find_keymap("n", "<C-S-Q>")
            assert.is_not_nil(km, "<C-S-Q> not found")
            assert.is_not_nil(km.desc:lower():find("close"), "desc missing 'close'")
            assert.is_not_nil(km.desc:lower():find("tab page"), "desc missing 'tab page'")
        end)

        for n = 1, 9 do
            it("goto tab page " .. n .. " <C-S-" .. n .. ">", function()
                local km = h.find_keymap("n", "<C-S-" .. n .. ">")
                assert.is_not_nil(km, "<C-S-" .. n .. "> not found")
                assert.is_not_nil(km.desc:lower():find("tab page " .. n), "desc missing 'tab page " .. n .. "'")
            end)
        end
    end)

    -- Insert mode keymaps
    describe("insert mode", function()
        it("exit insert and undo <C-c>", function()
            local km = h.find_keymap("i", "<C-c>")
            assert.is_not_nil(km, "<C-c> not found in insert mode")
            assert.is_not_nil(km.desc:lower():find("leave insert"), "desc missing 'leave insert'")
        end)

        it("delete word backwards <S-BS>", function()
            local km = h.find_keymap("i", "<S-BS>")
            assert.is_not_nil(km, "<S-BS> not found in insert mode")
            assert.is_not_nil(km.desc:lower():find("delete word"), "desc missing 'delete word'")
        end)
    end)

    describe("command mode", function()
        it("delete word backwards <S-BS>", function()
            local km = h.find_keymap("c", "<S-BS>")
            assert.is_not_nil(km, "<S-BS> not found in command mode")
            assert.is_not_nil(km.desc:lower():find("delete word"), "desc missing 'delete word'")
        end)
    end)

    describe("terminal mode word delete", function()
        it("delete word backwards <S-BS>", function()
            local km = h.find_keymap("t", "<S-BS>")
            assert.is_not_nil(km, "<S-BS> not found in terminal mode")
            assert.is_not_nil(km.desc:lower():find("delete word"), "desc missing 'delete word'")
        end)
    end)

    describe("terminal mode esc pass-through", function()
        it("raw esc to terminal <Esc>", function()
            local km = h.find_keymap("t", "<Esc>")
            assert.is_not_nil(km, "<Esc> not found in terminal mode")
            assert.is_not_nil(km.desc:lower():find("raw esc"), "desc missing 'raw esc'")
        end)
    end)

    describe("terminal mode shift-tab pass-through", function()
        it("<S-Tab> sends CSI Z to terminal", function()
            local km = h.find_keymap("t", "<S-Tab>")
            assert.is_not_nil(km, "<S-Tab> not found in terminal mode")
            assert.is_not_nil(km.desc:lower():find("shift%+tab"), "desc missing 'shift+tab'")
        end)
    end)

    describe("terminal mode alt-p pass-through", function()
        it("<M-p> sends ESC p to terminal", function()
            local km = h.find_keymap("t", "<M-p>")
            assert.is_not_nil(km, "<M-p> not found in terminal mode")
            assert.is_not_nil(km.desc:lower():find("alt%+p"), "desc missing 'alt+p'")
        end)
    end)

    -- Spelling keymaps
    describe("spelling", function()
        it("]s (next misspelled)", function()
            local km = h.find_keymap("n", "]s")
            assert.is_not_nil(km, "]s not found")
            assert.is_not_nil(km.desc:lower():find("spell"), "desc missing 'spell'")
        end)

        it("[s (previous misspelled)", function()
            local km = h.find_keymap("n", "[s")
            assert.is_not_nil(km, "[s not found")
            assert.is_not_nil(km.desc:lower():find("spell"), "desc missing 'spell'")
        end)
    end)

    -- Visual mode keymaps
    describe("visual mode", function()
        it("<C-j> (move selection down)", function()
            local km = h.find_keymap("v", "<C-j>")
            assert.is_not_nil(km, "<C-j> not found in visual mode")
            assert.is_not_nil(km.desc:lower():find("move"), "desc missing 'move'")
        end)

        it("<C-k> (move selection up)", function()
            local km = h.find_keymap("v", "<C-k>")
            assert.is_not_nil(km, "<C-k> not found in visual mode")
            assert.is_not_nil(km.desc:lower():find("move"), "desc missing 'move'")
        end)
    end)

    -- Terminal mode keymaps
    describe("terminal mode", function()
        it("exit terminal <C-\\><C-n>", function()
            local km = h.find_keymap("t", "<C-\\><C-n>")
            assert.is_not_nil(km, "<C-\\><C-n> not found in terminal mode")
            assert.is_not_nil(km.desc:lower():find("exit terminal"), "desc missing 'exit terminal'")
        end)

        local terminal_nav = {
            { "<C-w>h", "left" },
            { "<C-w>l", "right" },
            { "<C-w>j", "down" },
            { "<C-w>k", "up" },
            { "<C-w>w", "cycle" },
        }
        for _, nav in ipairs(terminal_nav) do
            it("terminal nav " .. nav[1], function()
                local km = h.find_keymap("t", nav[1])
                assert.is_not_nil(km, nav[1] .. " not found in terminal mode")
                assert.is_not_nil(km.desc:lower():find("terminal"), "desc missing 'terminal'")
            end)
        end
    end)

    -- LSP diagnostic keymaps (set in nvim-lsp-config init, always global)
    describe("LSP diagnostic keymaps", function()
        it("show line diagnostics gl", function()
            local km = h.find_keymap("n", "gl")
            assert.is_not_nil(km, "gl not found")
        end)

        it("previous diagnostic dn", function()
            local km = h.find_keymap("n", "dn")
            assert.is_not_nil(km, "dn not found")
        end)

        it("next diagnostic dN", function()
            local km = h.find_keymap("n", "dN")
            assert.is_not_nil(km, "dN not found")
        end)

        it("diagnostics to loclist <leader>q", function()
            local km = h.find_keymap("n", "<leader>q")
            assert.is_not_nil(km, "<leader>q not found")
        end)
    end)
end)
