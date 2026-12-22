local Extensions = require("harpoon.extensions")
local Logger = require("harpoon.logger")

---@param buf_name string
---@param root string
---@return string
local function normalize_path(buf_name, root)
    local relative = vim.fs.relpath(root, buf_name)
    return relative ~= nil and relative ~= "." and relative or buf_name
end

---@return string
local function cwd()
    return vim.uv.cwd() or vim.fn.getcwd()
end

local M = {}
M.DEFAULT_LIST = "__harpoon_files"

---@alias HarpoonListItem {value: any, context: any}
---@alias HarpoonListFileItem {value: string, context: {row: number, col: number}}
---@alias HarpoonListFileOptions {split?: boolean, vsplit?: boolean, tabedit?: boolean}

---@class HarpoonPartialConfigItem
---@field select_with_nil? boolean defaults to false
---@field encode? (fun(list_item: HarpoonListItem): string) | false false keeps the list out of the data file
---@field decode? (fun(obj: string): any)
---@field display? (fun(list_item: HarpoonListItem): string)
---@field select? (fun(list_item?: HarpoonListItem, list: HarpoonList, options: any?): nil)
---@field equals? (fun(list_line_a: HarpoonListItem, list_line_b: HarpoonListItem): boolean)
---@field create_list_item? fun(config: HarpoonPartialConfigItem, item: any?): HarpoonListItem?
---@field BufLeave? fun(evt: any, list: HarpoonList): nil
---@field VimLeavePre? fun(evt: any, list: HarpoonList): nil
---@field get_root_dir? fun(): string

---@class HarpoonSettings
---@field save_on_toggle boolean defaults to false
---@field sync_on_ui_close? boolean
---@field key (fun(): string)

---@class HarpoonPartialSettings
---@field save_on_toggle? boolean
---@field sync_on_ui_close? boolean
---@field key? (fun(): string)

---@class HarpoonConfig
---@field default HarpoonPartialConfigItem
---@field settings HarpoonSettings
---@field [string] HarpoonPartialConfigItem

---@class HarpoonPartialConfig
---@field default? HarpoonPartialConfigItem
---@field settings? HarpoonPartialSettings
---@field [string] HarpoonPartialConfigItem

---@param config HarpoonConfig
---@param name string
---@return HarpoonPartialConfigItem
function M.get_config(config, name)
    return vim.tbl_extend("force", {}, config.default, config[name] or {})
end

---@param list_config HarpoonPartialConfigItem
---@param path string path or URL of a file item
---@return string
function M.resolve_path(list_config, path)
    if vim.fn.isabsolutepath(path) == 1 or path:find("^%a[%w+.-]*://") then
        return path
    end
    return vim.fs.joinpath(list_config.get_root_dir(), path)
end

---@return HarpoonConfig
function M.get_default_config()
    return {
        settings = {
            save_on_toggle = false,
            sync_on_ui_close = false,

            key = cwd,
        },

        default = {
            select_with_nil = false,

            ---@param obj HarpoonListItem
            ---@return string
            encode = function(obj)
                return vim.json.encode(obj)
            end,

            ---@param str string
            ---@return HarpoonListItem
            decode = function(str)
                return vim.json.decode(str)
            end,

            ---@param list_item HarpoonListItem
            display = function(list_item)
                return list_item.value
            end,

            ---@param list_item? HarpoonListFileItem nil only if select_with_nil is set
            ---@param list HarpoonList
            ---@param options HarpoonListFileOptions
            select = function(list_item, list, options)
                Logger:log(
                    "config_default#select",
                    list_item,
                    list.name,
                    options
                )
                if list_item == nil then
                    return
                end

                options = options or {}

                local path = M.resolve_path(list.config, list_item.value)
                local bufnr = vim.fn.bufadd(path)
                local restore_position = not vim.api.nvim_buf_is_loaded(bufnr)
                if restore_position then
                    if not vim.uv.fs_stat(path) then
                        vim.notify(
                            ("harpoon: %s does not exist"):format(
                                list_item.value
                            ),
                            vim.log.levels.WARN
                        )
                    end
                    vim.fn.bufload(bufnr)
                    vim.bo[bufnr].buflisted = true
                end

                if options.vsplit then
                    vim.cmd("vsplit")
                elseif options.split then
                    vim.cmd("split")
                elseif options.tabedit then
                    vim.cmd("tabedit")
                end

                vim.api.nvim_set_current_buf(bufnr)

                if restore_position then
                    local context = list_item.context
                    local row = math.min(
                        math.max(context.row, 1),
                        vim.api.nvim_buf_line_count(bufnr)
                    )
                    local line = vim.api.nvim_buf_get_lines(
                        bufnr,
                        row - 1,
                        row,
                        false
                    )[1]
                    local col = math.min(math.max(context.col, 0), #line)

                    vim.api.nvim_win_set_cursor(0, { row, col })

                    if row ~= context.row or col ~= context.col then
                        context.row = row
                        context.col = col
                        local _, idx = list:get_by_value(list_item.value)
                        Extensions.extensions:emit(
                            Extensions.event_names.POSITION_UPDATED,
                            { list = list, item = list_item, idx = idx }
                        )
                    end
                end

                Extensions.extensions:emit(Extensions.event_names.NAVIGATE, {
                    buffer = bufnr,
                })
            end,

            ---@param list_item_a HarpoonListItem
            ---@param list_item_b HarpoonListItem
            equals = function(list_item_a, list_item_b)
                if list_item_a == nil and list_item_b == nil then
                    return true
                elseif list_item_a == nil or list_item_b == nil then
                    return false
                end

                return list_item_a.value == list_item_b.value
            end,

            get_root_dir = cwd,

            --- nil for buffers that are not normal files, such as terminals
            ---@param config HarpoonPartialConfigItem
            ---@param name? any
            ---@return HarpoonListItem?
            create_list_item = function(config, name)
                local buf_name = vim.api.nvim_buf_get_name(0)
                local current_name =
                    normalize_path(buf_name, config.get_root_dir())
                if name == nil then
                    if buf_name == "" or vim.bo.buftype ~= "" then
                        return nil
                    end
                    name = current_name
                end
                if name == "" then
                    return nil
                end

                Logger:log("config_default#create_list_item", name)

                local pos = { 1, 0 }
                if name == current_name then
                    pos = vim.api.nvim_win_get_cursor(0)
                end

                return {
                    value = name,
                    context = {
                        row = pos[1],
                        col = pos[2],
                    },
                }
            end,

            ---@param arg {buf: number}
            ---@param list HarpoonList
            BufLeave = function(arg, list)
                local bufname = normalize_path(
                    vim.api.nvim_buf_get_name(arg.buf),
                    list.config.get_root_dir()
                )
                local item, idx = list:get_by_value(bufname)
                local winid = vim.fn.bufwinid(arg.buf)
                if not item or winid == -1 then
                    return
                end

                local row, col = unpack(vim.api.nvim_win_get_cursor(winid))
                if item.context.row == row and item.context.col == col then
                    return
                end

                Logger:log(
                    "config_default#BufLeave updating position",
                    arg.buf,
                    bufname,
                    item,
                    "to position",
                    { row, col }
                )

                item.context.row = row
                item.context.col = col

                Extensions.extensions:emit(
                    Extensions.event_names.POSITION_UPDATED,
                    { list = list, item = item, idx = idx }
                )
            end,
        },
    }
end

local LIST_FUNCTION_FIELDS = {
    "decode",
    "display",
    "select",
    "equals",
    "create_list_item",
    "BufLeave",
    "VimLeavePre",
    "get_root_dir",
}

---@param name string
---@param list_config HarpoonPartialConfigItem
local function validate_list_config(name, list_config)
    vim.validate(name, list_config, "table")
    vim.validate(
        name .. ".select_with_nil",
        list_config.select_with_nil,
        "boolean",
        true
    )
    vim.validate(name .. ".encode", list_config.encode, function(encode)
        return encode == nil or encode == false or type(encode) == "function"
    end, "a function or false")
    for _, field in ipairs(LIST_FUNCTION_FIELDS) do
        vim.validate(name .. "." .. field, list_config[field], "function", true)
    end
end

---@param settings HarpoonPartialSettings
local function validate_settings(settings)
    vim.validate("settings", settings, "table")
    vim.validate("settings.key", settings.key, "function", true)
    vim.validate(
        "settings.save_on_toggle",
        settings.save_on_toggle,
        "boolean",
        true
    )
    vim.validate(
        "settings.sync_on_ui_close",
        settings.sync_on_ui_close,
        "boolean",
        true
    )
end

---@param partial_config HarpoonPartialConfig?
---@param config HarpoonConfig updated in place
---@return HarpoonConfig
function M.merge_config(partial_config, config)
    partial_config = partial_config or {}
    for k, v in pairs(partial_config) do
        if k == "settings" then
            validate_settings(v)
        else
            validate_list_config(k, v)
        end
    end

    for k, v in pairs(partial_config) do
        if k == "settings" then
            config.settings = vim.tbl_extend("force", config.settings, v)
        elseif k == "default" then
            config.default = vim.tbl_extend("force", config.default, v)
        else
            config[k] = vim.tbl_extend("force", config[k] or {}, v)
        end
    end
    return config
end

return M
