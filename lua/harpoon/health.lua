local data = require("harpoon.data")

local M = {}

---@param path string
---@return boolean
local function decodes(path)
    local ok, contents = pcall(vim.fn.readblob, path)
    return ok and pcall(vim.json.decode, contents)
end

local function check_data_dir()
    local dir = data.info().data_path
    if not vim.uv.fs_stat(dir) then
        vim.health.info(dir .. " does not exist, it is created on first save")
    elseif vim.uv.fs_access(dir, "W") then
        vim.health.ok(dir .. " is writable")
    else
        vim.health.error(dir .. " is not writable")
    end
end

local function check_project_file()
    local path = data.key_path(require("harpoon").config.settings.key())
    if not vim.uv.fs_stat(path) then
        vim.health.info("no data file yet for this project: " .. path)
    elseif decodes(path) then
        vim.health.ok("data file is valid JSON: " .. path)
    else
        vim.health.error("data file is not valid JSON: " .. path)
    end
end

local function check_backups()
    local pattern = vim.fs.joinpath(data.info().data_path, "*.bad*")
    local backups = vim.fn.glob(pattern, true, true)
    for _, backup in ipairs(backups) do
        vim.health.warn("corrupt data file moved aside: " .. backup)
    end
end

function M.check()
    vim.health.start("harpoon")

    if vim.fn.has("nvim-0.12") == 1 then
        vim.health.ok("Neovim >= 0.12")
    else
        vim.health.error("Neovim >= 0.12 is required")
    end

    if require("harpoon").hooks_setup then
        vim.health.ok("setup was called")
    else
        vim.health.warn(
            "setup was not called, so positions are not saved on exit",
            'call `require("harpoon"):setup()`'
        )
    end

    check_data_dir()
    check_project_file()
    check_backups()
end

return M
