-- Cycle the width of the snacks.picker result list ("left side"):
--   normal (stock) -> half (narrow list) -> collapsed (no list) -> normal
--
-- "half" fixes the list box at a quarter of the picker width (its stock share
-- is ~half, since the preview takes the other half) and makes the preview
-- flex, taking over the freed space. File pickers show only the file name in
-- this state (formatters.file.filename_only), so the narrow rows stay
-- readable while the full path still filters.
-- "collapsed" hides the list window entirely (the same mechanism the stock
-- <a-p> toggle uses for the preview) and moves the preview below the input
-- row, so input + preview span the full picker width (like the ivy layout).
--
-- State lives on the picker instance (`picker._list_width`), so pickers open
-- in their stock layout. Layouts where the list's box and the preview are not
-- siblings inside a horizontal box (vertical, sidebar) are not supported:
-- the toggle warns and keeps the stock layout. Keymaps: <c-w>< narrows
-- (normal -> half -> collapsed) and <c-w>> widens (back toward normal) in the
-- picker's input and list windows; see lua/plugins/ui/snacks.lua.
local M = {}

local NEXT = { normal = "half", half = "collapsed", collapsed = "normal" }
local PREV = { normal = "collapsed", half = "normal", collapsed = "half" }

--- Next state in the cycle (narrowing)
---@param state? string
---@return string
function M.next(state)
  if not NEXT[state] then
    state = "normal"
  end
  return NEXT[state]
end

--- Previous state in the cycle (widening)
---@param state? string
---@return string
function M.prev(state)
  if not NEXT[state] then
    state = "normal"
  end
  return PREV[state]
end

--- Locate the list's parent box ("left side") and the preview widget in a
--- layout box tree. Returns nils when they are not siblings inside a
--- horizontal box (e.g. the "vertical"/"sidebar" layouts stack them).
---@param tree snacks.layout.Box|snacks.layout.Win
---@return snacks.layout.Box? left box containing the list
---@return snacks.layout.Win? preview widget
---@return snacks.layout.Box? preview parent box
function M.widgets(tree)
  local list_box, preview, preview_box
  local function walk(node, parent)
    if type(node) ~= "table" then
      return
    end
    if node.win == "preview" then
      preview, preview_box = node, parent
    elseif node.win == "list" then
      list_box = parent
    end
    for _, child in ipairs(node) do
      walk(child, node)
    end
  end
  walk(tree, nil)
  -- siblings in a horizontal box: either the same box (ivy-style, where the
  -- horizontal box directly holds list+preview), or the list's box is an
  -- array child of the preview's box (default layout: [left-box, preview])
  local siblings = list_box
    and preview_box
    and preview_box.box == "horizontal"
    and (preview_box == list_box or vim.tbl_contains(preview_box, list_box))
  if not siblings then
    return nil, nil, nil
  end
  return list_box, preview, preview_box
end

--- While the list window is hidden, its render() returns early and skips the
--- "current item changed" check that drives the preview -- the preview would
--- freeze on the last shown item. Wrap the list's render once per picker to
--- re-run that check while the list is collapsed.
---@param picker snacks.Picker
local function bridge_preview(picker)
  local list = picker.list
  if list._width_preview_hook then
    return
  end
  list._width_preview_hook = true
  local stock_render = list.render
  list.render = function(self, ...)
    if not self.win:win_valid() then
      local current = self:current()
      if self._current ~= current then
        self._current = current
        if not self.did_preview then
          self.did_preview = true
          picker:show_preview()
        else
          vim.schedule(function()
            if not picker.closed then
              picker:_throttled_preview()
            end
          end)
        end
      end
      return
    end
    return stock_render(self, ...)
  end
end

--- Apply a width state to a live picker.
---@param picker snacks.Picker
---@param state "normal"|"half"|"collapsed"
---@return boolean ok false when the layout is unsupported (nothing changed)
function M.apply(picker, state)
  local layout = picker.layout
  local orig = picker._list_width_orig
  if not orig then
    -- capture the stock layout once, so the other states can restore it
    local left, preview, preview_box = M.widgets(layout.opts.layout)
    if not (left and preview) then
      return false
    end
    local index
    for i, child in ipairs(preview_box) do
      if child == preview then
        index = i
        break
      end
    end
    orig = {
      left_box = left,
      preview = preview,
      parent = preview_box,
      index = index,
      left_width = left.width,
      preview_width = preview.width,
      filename_only = picker.opts.formatters.file.filename_only,
      list_hidden = layout:is_hidden("list"),
    }
    picker._list_width_orig = orig
  end
  local left, preview = orig.left_box, orig.preview

  if state == "collapsed" then
    -- park the preview inside the list's box (below the input row) and let
    -- both flex: with the list hidden, input + preview span the full width
    if not vim.tbl_contains(left, preview) then
      for i, child in ipairs(orig.parent) do
        if child == preview then
          table.remove(orig.parent, i)
          break
        end
      end
      left[#left + 1] = preview
    end
    left.width, preview.width = nil, nil
  else
    -- restore the stock shape: preview back beside the list box
    if vim.tbl_contains(left, preview) then
      for i, child in ipairs(left) do
        if child == preview then
          table.remove(left, i)
          break
        end
      end
      table.insert(orig.parent, orig.index or (#orig.parent + 1), preview)
    end
    if state == "half" then
      -- the list shrinks to 25% of the picker width (half its stock ~50%
      -- share) and the preview becomes flex, taking over the freed space
      left.width, preview.width = 0.25, nil
    else
      left.width, preview.width = orig.left_width, orig.preview_width
    end
    picker.opts.formatters.file.filename_only = state == "half" or orig.filename_only
  end

  -- when visibility changes, picker:toggle updates the layout and refocuses;
  -- otherwise a plain layout update re-renders the list (picking up
  -- filename_only) and refreshes the preview
  local want_hidden = state == "collapsed"
  local list_hidden = layout:is_hidden("list") and true or false
  if list_hidden == want_hidden then
    layout:update()
  else
    picker:toggle("list", { enable = not want_hidden })
  end
  if want_hidden then
    bridge_preview(picker)
  end
  return true
end

--- Cycle to the next (narrower) or, with `wider`, previous width state.
--- Warns and keeps the current state when the picker uses an unsupported
--- layout.
---@param picker snacks.Picker
---@param wider? boolean
function M.cycle(picker, wider)
  local state = wider and M.prev(picker._list_width) or M.next(picker._list_width)
  if not M.apply(picker, state) then
    Snacks.notify.warn("List width toggle: unsupported layout", { title = "Snacks Picker" })
    return
  end
  picker._list_width = state
end

return M
