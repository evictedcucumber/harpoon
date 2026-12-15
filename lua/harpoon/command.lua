local harpoon = require("harpoon")

---@param msg string
---@param level? integer
local function notify(msg, level)
    vim.notify("harpoon: " .. msg, level or vim.log.levels.INFO)
end

---@param list HarpoonList
---@return integer[] slots of the items whose file no longer exists
local function missing_slots(list)
    local root = list.config.get_root_dir()
    local missing = {}
    for i = 1, list._length do
        local item = list.items[i]
        if item then
            local path = item.value
            if vim.fn.isabsolutepath(path) == 0 then
                path = vim.fs.joinpath(root, path)
            end
            if not vim.uv.fs_stat(path) then
                table.insert(missing, i)
            end
        end
    end
    return missing
end

local subcommands = {}

function subcommands.add()
    harpoon:list():add()
end

function subcommands.remove()
    harpoon:list():remove()
end

function subcommands.menu()
    harpoon.ui:toggle_quick_menu(harpoon:list())
end

---@param arg? string
function subcommands.select(arg)
    local n = tonumber(arg)
    if not n or n < 1 or n ~= math.floor(n) then
        notify("select needs a positive integer", vim.log.levels.ERROR)
        return
    end
    harpoon:list():select(n)
end

function subcommands.next()
    harpoon:list():next()
end

function subcommands.prev()
    harpoon:list():prev()
end

function subcommands.clear()
    harpoon:list():clear()
end

function subcommands.prune()
    local list = harpoon:list()
    local missing = missing_slots(list)
    for _, i in ipairs(missing) do
        list:remove_at(i)
    end
    notify(("pruned %d missing marks"):format(#missing))
end

function subcommands.pick()
    local list = harpoon:list()
    local slots = {}
    for i = 1, list._length do
        if list.items[i] then
            table.insert(slots, i)
        end
    end
    if #slots == 0 then
        notify("the list is empty")
        return
    end
    vim.ui.select(slots, {
        prompt = "Harpoon",
        format_item = function(i)
            return ("%d  %s"):format(i, list.config.display(list.items[i]))
        end,
    }, function(i)
        if i then
            list:select(i)
        end
    end)
end

local M = {}

---@param args string[] subcommand name followed by its arguments
function M.run(args)
    local run = subcommands[args[1]]
    if not run then
        notify(("unknown subcommand %q"):format(args[1]), vim.log.levels.ERROR)
        return
    end
    run(args[2])
end

---@param arglead string
---@return string[]
function M.complete(arglead)
    local names = vim.tbl_keys(subcommands)
    table.sort(names)
    return vim.tbl_filter(function(name)
        return vim.startswith(name, arglead)
    end, names)
end

return M
