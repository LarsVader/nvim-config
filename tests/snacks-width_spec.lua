-- Tests for lua/lars/snacks-width.lua (picker list-width cycle).
-- Uses a stub picker with a layout box tree; no real picker windows needed.
describe("snacks-width", function()
    local sw = require("lars.snacks-width")

    -- Layout tree fixtures (shapes follow snacks' config/layouts.lua)
    local function default_tree()
        return {
            box = "horizontal",
            width = 0.8,
            {
                box = "vertical",
                border = true,
                { win = "input", height = 1, border = "bottom" },
                { win = "list", border = "none" },
            },
            { win = "preview", border = true, width = 0.5 },
        }
    end

    local function ivy_tree()
        return {
            box = "vertical",
            { win = "input", height = 1, border = "bottom" },
            {
                box = "horizontal",
                { win = "list", border = "none" },
                { win = "preview", width = 0.6, border = "left" },
            },
        }
    end

    local function vertical_tree()
        return {
            box = "vertical",
            { win = "input", height = 1, border = "bottom" },
            { win = "list", border = "none" },
            { win = "preview", height = 0.4, border = "top" },
        }
    end

    -- Fake picker: records layout updates, win toggles and preview refreshes
    local function fake_picker(tree, opts)
        opts = opts or {}
        local picker
        local st = { updates = 0, toggles = {}, previews = 0, stock_renders = 0 }
        picker = {
            opts = { formatters = { file = { filename_only = opts.filename_only } } },
            _list_width = opts.state,
            closed = false,
            layout = {
                opts = { layout = tree },
                is_hidden = function(_, win) return st.hidden and st.hidden[win] == true end,
                update = function() st.updates = st.updates + 1 end,
            },
            toggle = function(_, win, o)
                st.toggles[#st.toggles + 1] = { win = win, enable = o and o.enable }
                st.hidden = st.hidden or {}
                st.hidden[win] = not (o and o.enable)
            end,
            show_preview = function() st.previews = st.previews + 1 end,
            _throttled_preview = function() st.previews = st.previews + 1 end,
        }
        picker.list = {
            -- minimal list stub; the bridge tests replace this wholesale
            win = { win_valid = function() return true end },
            current = function() return nil end,
            render = function() end,
        }
        return picker, st
    end

    describe("next / prev", function()
        it("cycles forward", function()
            assert.equals("half", sw.next("normal"))
            assert.equals("collapsed", sw.next("half"))
            assert.equals("normal", sw.next("collapsed"))
        end)

        it("cycles backward", function()
            assert.equals("collapsed", sw.prev("normal"))
            assert.equals("half", sw.prev("collapsed"))
            assert.equals("normal", sw.prev("half"))
        end)

        it("defaults to normal for unknown/nil states", function()
            assert.equals("half", sw.next(nil))
            assert.equals("half", sw.next("bogus"))
            assert.equals("collapsed", sw.prev(nil))
            assert.equals("collapsed", sw.prev("bogus"))
        end)
    end)

    describe("widgets", function()
        it("finds list box and preview in the default layout", function()
            local tree = default_tree()
            local left, preview = sw.widgets(tree)
            assert.is_not_nil(left)
            assert.equals("vertical", left.box)
            assert.equals("preview", preview.win)
        end)

        it("finds siblings in the ivy layout", function()
            local tree = ivy_tree()
            local left, preview = sw.widgets(tree)
            assert.is_not_nil(left)
            assert.equals("horizontal", left.box)
            assert.equals("preview", preview.win)
        end)

        it("returns nil for stacked (vertical) layouts", function()
            local left, preview = sw.widgets(vertical_tree())
            assert.is_nil(left)
            assert.is_nil(preview)
        end)
    end)

    describe("apply", function()
        it("half narrows the list and sets filename_only", function()
            local tree = default_tree()
            local picker, st = fake_picker(tree)
            assert.is_true(sw.apply(picker, "half"))
            local left, preview = sw.widgets(tree)
            assert.equals(0.25, left.width)
            assert.is_nil(preview.width)
            assert.is_true(picker.opts.formatters.file.filename_only)
            assert.equals(1, st.updates)
            assert.equals(0, #st.toggles) -- list stays visible
        end)

        it("collapsed hides the list and parks the preview below the input", function()
            local tree = default_tree()
            local picker, st = fake_picker(tree)
            assert.is_true(sw.apply(picker, "collapsed"))
            -- collapsed shape: widgets() no longer matches (preview is inside
            -- the vertical box), so inspect the tree directly
            local left = tree[1]
            assert.is_nil(left.width) -- list box goes flex, spans full width
            assert.equals(1, #tree) -- root keeps only the left box
            assert.equals("preview", left[3].win) -- after input + list
            assert.is_nil(left[3].width)
            assert.equals(1, #st.toggles)
            assert.equals("list", st.toggles[1].win)
            assert.is_false(st.toggles[1].enable)
        end)

        it("collapsed keeps the ivy shape (preview already below the input)", function()
            local tree = ivy_tree()
            local picker, st = fake_picker(tree)
            assert.is_true(sw.apply(picker, "collapsed"))
            local left, preview = sw.widgets(tree)
            assert.equals("horizontal", left.box)
            assert.equals("preview", preview.win)
            assert.equals(1, #st.toggles)
        end)

        it("normal restores the stock layout", function()
            local tree = default_tree()
            local picker, st = fake_picker(tree)
            sw.apply(picker, "half")
            sw.apply(picker, "collapsed")
            st.updates, st.toggles = 0, {}
            assert.is_true(sw.apply(picker, "normal"))
            local left, preview = sw.widgets(tree)
            assert.is_nil(left.width) -- default list box has no width
            assert.equals(0.5, preview.width)
            -- stock shape: preview is the root's second child again
            assert.equals(2, #tree)
            assert.equals("preview", tree[2].win)
            assert.is_nil(picker.opts.formatters.file.filename_only)
            assert.equals(1, #st.toggles) -- list re-shown
            assert.is_true(st.toggles[1].enable)
        end)

        it("normal preserves an original filename_only of true", function()
            local tree = default_tree()
            local picker = fake_picker(tree, { filename_only = true })
            sw.apply(picker, "half")
            sw.apply(picker, "normal")
            assert.is_true(picker.opts.formatters.file.filename_only)
        end)

        it("returns false and changes nothing on unsupported layouts", function()
            local tree = vertical_tree()
            local picker, st = fake_picker(tree)
            assert.is_false(sw.apply(picker, "half"))
            assert.equals(0, st.updates)
            assert.equals(0, #st.toggles)
            assert.is_nil(picker._list_width_orig)
        end)

        it("re-shown list comes back visible from collapsed", function()
            local tree = default_tree()
            local picker, st = fake_picker(tree)
            sw.apply(picker, "collapsed")
            assert.is_true(picker.layout:is_hidden("list"))
            sw.apply(picker, "half")
            assert.is_false(picker.layout:is_hidden("list"))
        end)
    end)

    describe("cycle", function()
        it("walks the full forward cycle", function()
            local tree = default_tree()
            local picker = fake_picker(tree)
            sw.cycle(picker)
            assert.equals("half", picker._list_width)
            sw.cycle(picker)
            assert.equals("collapsed", picker._list_width)
            sw.cycle(picker)
            assert.equals("normal", picker._list_width)
            -- fully restored
            local left, preview = sw.widgets(tree)
            assert.is_nil(left.width)
            assert.equals(0.5, preview.width)
        end)

        it("walks backward with back=true", function()
            local tree = default_tree()
            local picker = fake_picker(tree)
            sw.cycle(picker, true)
            assert.equals("collapsed", picker._list_width)
            sw.cycle(picker, true)
            assert.equals("half", picker._list_width)
            sw.cycle(picker, true)
            assert.equals("normal", picker._list_width)
        end)

        it("warns and keeps the state on unsupported layouts", function()
            local warned = false
            local orig = Snacks.notify.warn
            Snacks.notify.warn = function() warned = true end
            local picker = fake_picker(vertical_tree())
            sw.cycle(picker)
            Snacks.notify.warn = orig
            assert.is_true(warned)
            assert.is_nil(picker._list_width) -- unchanged
        end)
    end)

    describe("preview bridge (collapsed)", function()
        it("drives the preview while the list window is hidden", function()
            local tree = default_tree()
            local picker, st = fake_picker(tree)
            -- list stub: window invalid (hidden), current item changes
            local item = "first"
            picker.list = {
                win = { win_valid = function() return false end },
                current = function() return item end,
                _current = "previous",
                render = function() end, -- stock render, replaced by the bridge
            }
            sw.apply(picker, "collapsed")

            picker.list:render()
            assert.equals(1, st.previews, "preview follows first current-item change")
            assert.equals("first", picker.list._current)

            item = "second"
            picker.list:render()
            vim.wait(100, function() return st.previews >= 2 end, 10)
            assert.equals(2, st.previews, "preview follows later current changes (scheduled)")

            -- unchanged current: no extra preview refresh
            local before = st.previews
            picker.list:render()
            assert.equals(before, st.previews)
        end)

        it("falls back to the stock render when the list is visible", function()
            local picker, st = fake_picker(default_tree())
            picker.list = {
                win = { win_valid = function() return true end },
                current = function() return nil end,
                render = function() st.stock_renders = st.stock_renders + 1 end,
            }
            sw.apply(picker, "half") -- list still visible, no bridge
            picker.list:render()
            assert.equals(1, st.stock_renders)
            assert.equals(0, st.previews)
        end)
    end)
end)
