local Buffer = require("harpoon.buffer")
local Logger = require("harpoon.logger")
local Extensions = require("harpoon.extensions")

---@class HarpoonToggleOptions
---@field border? any this value is directly passed to nvim_open_win; defaults to 'winborder', else "single"
---@field title_pos? any this value is directly passed to nvim_open_win
---@field title? string this value is directly passed to nvim_open_win
---@field ui_width_ratio? number this is the ratio of the editor width to use
---@field ui_max_width? number this is the max width the window can be
---@field height_in_lines? number the height of the window in lines, defaults to 8

---@class HarpoonUI
---@field win_id? number
---@field bufnr? number
---@field closing? boolean
---@field settings HarpoonSettings
---@field active_list? HarpoonList
local HarpoonUI = {}

---@param list? HarpoonList
---@return string
local function list_name(list)
    return list and list.name or "nil"
end

HarpoonUI.__index = HarpoonUI

---@param settings HarpoonSettings
---@return HarpoonUI
function HarpoonUI:new(settings)
    return setmetatable({
        win_id = nil,
        bufnr = nil,
        active_list = nil,
        settings = settings,
    }, self)
end

function HarpoonUI:close_menu()
    if self.closing then
        return
    end

    self.closing = true
    local ok, err = pcall(function()
        Logger:log(
            "ui#close_menu name: ",
            list_name(self.active_list),
            "win and bufnr",
            {
                win = self.win_id,
                bufnr = self.bufnr,
            }
        )

        if self.bufnr ~= nil and vim.api.nvim_buf_is_valid(self.bufnr) then
            vim.api.nvim_buf_delete(self.bufnr, { force = true })
        end

        if self.win_id ~= nil and vim.api.nvim_win_is_valid(self.win_id) then
            vim.api.nvim_win_close(self.win_id, true)
        end

        self.active_list = nil
        self.win_id = nil
        self.bufnr = nil
    end)
    self.closing = false
    if not ok then
        error(err, 0)
    end
end

---@param toggle_opts HarpoonToggleOptions
---@return number win_id
---@return number bufnr
local function create_window(toggle_opts)
    local width =
        math.floor(vim.o.columns * (toggle_opts.ui_width_ratio or 0.62569))
    if toggle_opts.ui_max_width then
        width = math.min(width, toggle_opts.ui_max_width)
    end

    local height = toggle_opts.height_in_lines or 8
    local border = toggle_opts.border
        or (vim.o.winborder ~= "" and vim.o.winborder or "single")

    local win_config = {
        relative = "editor",
        row = math.floor(((vim.o.lines - height) / 2) - 1),
        col = math.floor((vim.o.columns - width) / 2),
        width = width,
        height = height,
        style = "minimal",
        border = border,
    }
    if border ~= "none" then
        win_config.title = toggle_opts.title or "Harpoon"
        win_config.title_pos = toggle_opts.title_pos or "left"
    end

    local bufnr = vim.api.nvim_create_buf(false, true)
    local win_id = vim.api.nvim_open_win(bufnr, true, win_config)

    Buffer.setup_autocmds_and_keymaps(bufnr)
    vim.wo[win_id].number = true
    vim.wo[win_id].winhighlight =
        "NormalFloat:HarpoonNormal,FloatBorder:HarpoonBorder,FloatTitle:HarpoonTitle"

    return win_id, bufnr
end

---@param list? HarpoonList
---@param opts? HarpoonToggleOptions
function HarpoonUI:toggle_quick_menu(list, opts)
    if self.closing then
        return
    end

    if self.win_id ~= nil or list == nil then
        if self.win_id == nil then
            return
        end
        Logger:log("ui#toggle_quick_menu#closing", list_name(list))
        if self.settings.save_on_toggle then
            self:save()
        end
        self:close_menu()
        return
    end

    -- grab the current file before opening the quick menu
    local current_file = vim.api.nvim_buf_get_name(0)

    Logger:log("ui#toggle_quick_menu#opening", list.name)
    local win_id, bufnr = create_window(opts or {})

    self.win_id = win_id
    self.bufnr = bufnr
    self.active_list = list

    local contents = list:display()

    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, contents)
    vim.bo[bufnr].modified = false

    Extensions.extensions:emit(Extensions.event_names.UI_CREATE, {
        win_id = win_id,
        bufnr = bufnr,
        current_file = current_file,
        contents = contents,
    })
end

---@param options? HarpoonListFileOptions
function HarpoonUI:select_menu_item(options)
    if self.win_id == nil or self.active_list == nil then
        return
    end

    local idx = vim.api.nvim_win_get_cursor(self.win_id)[1]

    -- must first save any updates potentially made to the list before
    -- navigating
    self:save()

    Logger:log("ui#select_menu_item selecting item", idx, "options", options)

    local list = self.active_list
    self:close_menu()
    list:select(idx, options)
end

function HarpoonUI:save()
    if
        self.active_list == nil
        or self.bufnr == nil
        or not vim.api.nvim_buf_is_valid(self.bufnr)
    then
        return
    end

    local lines = vim.api.nvim_buf_get_lines(self.bufnr, 0, -1, true)

    Logger:log("ui#save", lines)
    self.active_list:resolve_displayed(lines, #lines)
    if self.settings.sync_on_ui_close then
        require("harpoon"):sync()
    end
end

---@param settings HarpoonSettings
function HarpoonUI:configure(settings)
    self.settings = settings
end

return HarpoonUI
