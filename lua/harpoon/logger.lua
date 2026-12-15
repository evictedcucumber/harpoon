---@class HarpoonLog
---@field lines string[]
---@field max_lines number
local HarpoonLog = {}

HarpoonLog.__index = HarpoonLog

---@return HarpoonLog
function HarpoonLog:new()
    return setmetatable({
        lines = {},
        max_lines = 50,
    }, self)
end

---@vararg any
function HarpoonLog:log(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local item = select(i, ...)
        parts[i] = type(item) == "string" and item or vim.inspect(item)
    end

    local line = vim.trim((table.concat(parts, " "):gsub("%s+", " ")))
    table.insert(self.lines, line)

    while #self.lines > self.max_lines do
        table.remove(self.lines, 1)
    end
end

function HarpoonLog:clear()
    self.lines = {}
end

function HarpoonLog:show()
    local bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, self.lines)
    vim.api.nvim_win_set_buf(0, bufnr)
end

return HarpoonLog:new()
