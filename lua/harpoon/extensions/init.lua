local Logger = require("harpoon.logger")

---@class HarpoonExtensions
---@field listeners HarpoonExtension[]
local HarpoonExtensions = {}

---@class HarpoonExtension
---@field ADD? fun(...): nil
---@field SELECT? fun(...): nil
---@field REMOVE? fun(...): nil
---@field REPLACE? fun(...): nil
---@field LIST_CHANGE? fun(...): nil
---@field UI_CREATE? fun(...): nil
---@field SETUP_CALLED? fun(...): nil
---@field LIST_CREATED? fun(...): nil
---@field LIST_READ? fun(...): nil
---@field NAVIGATE? fun(...): nil
---@field POSITION_UPDATED? fun(...): nil

HarpoonExtensions.__index = HarpoonExtensions

function HarpoonExtensions:new()
    return setmetatable({
        listeners = {},
    }, self)
end

---@param extension HarpoonExtension
function HarpoonExtensions:add_listener(extension)
    table.insert(self.listeners, extension)
end

---@param type string
---@param ... any
function HarpoonExtensions:emit(type, ...)
    for _, cb in ipairs(self.listeners) do
        if cb[type] then
            local ok, err = pcall(cb[type], ...)
            if not ok then
                Logger:log("extension error on", type, err)
                vim.notify(
                    ("harpoon: extension error on %s: %s"):format(type, err),
                    vim.log.levels.ERROR
                )
            end
        end
    end
end

local extensions = HarpoonExtensions:new()
local Builtins = {}
local ns = vim.api.nvim_create_namespace("harpoon")

function Builtins.command_on_nav(cmd)
    return {
        NAVIGATE = function()
            vim.cmd(cmd)
        end,
    }
end

function Builtins.navigate_with_number()
    return {
        UI_CREATE = function(cx)
            for i = 1, 9 do
                vim.keymap.set("n", tostring(i), function()
                    if i > vim.api.nvim_buf_line_count(cx.bufnr) then
                        return
                    end
                    vim.api.nvim_win_set_cursor(cx.win_id, { i, 0 })
                    require("harpoon").ui:select_menu_item()
                end, {
                    buffer = cx.bufnr,
                    desc = "Harpoon: select item " .. i,
                })
            end
        end,
    }
end

function Builtins.highlight_current_file()
    return {
        UI_CREATE = function(cx)
            local root = require("harpoon").ui.active_list.config.get_root_dir()
            local current = vim.fs.relpath(root, cx.current_file)
                or cx.current_file
            for line_number, file in ipairs(cx.contents) do
                if file ~= "" and file == current then
                    vim.api.nvim_buf_set_extmark(
                        cx.bufnr,
                        ns,
                        line_number - 1,
                        0,
                        { line_hl_group = "HarpoonCurrentFile" }
                    )
                    vim.api.nvim_win_set_cursor(cx.win_id, { line_number, 0 })
                    break
                end
            end
        end,
    }
end

return {
    builtins = Builtins,
    extensions = extensions,
    event_names = {
        REPLACE = "REPLACE",
        ADD = "ADD",
        SELECT = "SELECT",
        REMOVE = "REMOVE",
        POSITION_UPDATED = "POSITION_UPDATED",

        --- This exists because the ui can change the list in dramatic ways
        --- so instead of emitting a REMOVE, then an ADD, we instead just emit
        --- LIST_CHANGE
        LIST_CHANGE = "LIST_CHANGE",

        UI_CREATE = "UI_CREATE",
        SETUP_CALLED = "SETUP_CALLED",
        LIST_CREATED = "LIST_CREATED",
        NAVIGATE = "NAVIGATE",
        LIST_READ = "LIST_READ",
    },
}
