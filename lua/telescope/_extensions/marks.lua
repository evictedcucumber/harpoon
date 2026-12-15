local action_state = require("telescope.actions.state")
local entry_display = require("telescope.pickers.entry_display")
local finders = require("telescope.finders")
local pickers = require("telescope.pickers")
local conf = require("telescope.config").values
local harpoon = require("harpoon")
local Extensions = require("harpoon.extensions")

local displayer = entry_display.create({
    separator = " - ",
    items = { { width = 2 }, { remaining = true } },
})

---@param list HarpoonList
---@param slot integer
---@return {slot: integer, item: HarpoonListItem}?
local function slot_entry(list, slot)
    local item = list:get(slot)
    if item and item.value ~= "" then
        return { slot = slot, item = item }
    end
end

local function make_finder()
    local list = harpoon:list()
    return finders.new_table({
        results = vim.iter(vim.fn.range(1, list:length()))
            :map(function(slot)
                return slot_entry(list, slot)
            end)
            :totable(),
        entry_maker = function(entry)
            local item = entry.item
            local line = item.value
                .. ":"
                .. item.context.row
                .. ":"
                .. item.context.col
            return {
                value = item,
                slot = entry.slot,
                ordinal = line,
                display = function()
                    return displayer({ tostring(entry.slot), line })
                end,
                lnum = item.context.row,
                col = item.context.col,
                filename = item.value,
            }
        end,
    })
end

local function refresh(prompt_bufnr)
    action_state
        .get_current_picker(prompt_bufnr)
        :refresh(make_finder(), { reset_prompt = true })
end

local function delete_harpoon_marks(prompt_bufnr)
    local picker = action_state.get_current_picker(prompt_bufnr)
    local selections = picker:get_multi_selection()
    if #selections == 0 then
        selections = { action_state.get_selected_entry() }
    end
    if #selections == 0 then
        return
    end

    if vim.fn.confirm("Delete selected mark(s)?", "&Yes\n&No") ~= 1 then
        return
    end

    local list = harpoon:list()
    for _, selection in ipairs(selections) do
        list:remove_at(selection.slot)
    end
    refresh(prompt_bufnr)
end

---@param delta integer -1 moves the mark up the list, 1 moves it down
local function move_mark(delta)
    return function(prompt_bufnr)
        local selection = action_state.get_selected_entry()
        if selection == nil then
            return
        end

        local list = harpoon:list()
        local from = selection.slot
        local to = from + delta
        while to >= 1 and to <= list:length() and list:get(to) == nil do
            to = to + delta
        end
        if to < 1 or to > list:length() then
            return
        end

        list.items[from], list.items[to] = list.items[to], list.items[from]
        Extensions.extensions:emit(Extensions.event_names.LIST_CHANGE)
        refresh(prompt_bufnr)
    end
end

return function(opts)
    opts = opts or {}

    pickers
        .new(opts, {
            prompt_title = "harpoon marks",
            finder = make_finder(),
            sorter = conf.generic_sorter(opts),
            previewer = conf.grep_previewer(opts),
            attach_mappings = function(_, map)
                for _, mode in ipairs({ "i", "n" }) do
                    map(mode, "<c-d>", delete_harpoon_marks)
                    map(mode, "<c-k>", move_mark(-1))
                    map(mode, "<c-j>", move_mark(1))
                end
                return true
            end,
        })
        :find()
end
