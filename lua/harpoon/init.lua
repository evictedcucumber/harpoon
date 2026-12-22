local Log = require("harpoon.logger")
local Ui = require("harpoon.ui")
local Data = require("harpoon.data")
local Config = require("harpoon.config")
local List = require("harpoon.list")
local Extensions = require("harpoon.extensions")
local HarpoonGroup = require("harpoon.autocmd")

---@class Harpoon
---@field config HarpoonConfig
---@field ui HarpoonUI
---@field _extensions HarpoonExtensions
---@field data HarpoonData
---@field logger HarpoonLog
---@field lists {[string]: {[string]: HarpoonList}}
---@field hooks_setup boolean
local Harpoon = {}

Harpoon.__index = Harpoon

---@param harpoon Harpoon
local function sync_on_change(harpoon)
    local function sync()
        harpoon:sync()
    end

    Extensions.extensions:add_listener({
        ADD = sync,
        REMOVE = sync,
        REPLACE = sync,
        LIST_CHANGE = sync,
    })
end

---@return Harpoon
function Harpoon:new()
    local config = Config.get_default_config()

    local harpoon = setmetatable({
        config = config,
        data = Data.Data:new(),
        logger = Log,
        ui = Ui:new(config.settings),
        _extensions = Extensions.extensions,
        lists = {},
        hooks_setup = false,
    }, self)
    sync_on_change(harpoon)

    return harpoon
end

---@param name string?
---@return HarpoonList
function Harpoon:list(name)
    if name == "settings" or name == "default" then
        error(
            ("harpoon: %q is reserved and cannot name a list"):format(name),
            2
        )
    end
    name = name or Config.DEFAULT_LIST

    local key = self.config.settings.key()
    local lists = self.lists[key]

    if not lists then
        lists = {}
        self.lists[key] = lists
    end

    local existing_list = lists[name]

    if existing_list then
        self._extensions:emit(Extensions.event_names.LIST_READ, existing_list)
        return existing_list
    end

    local data = self.data:data(key, name)
    local list_config = Config.get_config(self.config, name)

    local list = List.decode(list_config, name, data)
    self._extensions:emit(Extensions.event_names.LIST_CREATED, list)
    lists[name] = list

    return list
end

--- Writes the lists of every project seen in this session that changed.
function Harpoon:sync()
    for key, lists in pairs(self.lists) do
        for name, list in pairs(lists) do
            if list.config.encode ~= false then
                local ok, encoded = pcall(list.encode, list)
                if ok then
                    self.data:update(key, name, encoded)
                else
                    vim.notify(
                        ("harpoon: cannot encode list %s: %s"):format(
                            name,
                            encoded
                        ),
                        vim.log.levels.ERROR
                    )
                end
            end
        end
    end
    self.data:sync()
end

---@param extension HarpoonExtension
function Harpoon:extend(extension)
    self._extensions:add_listener(extension)
end

---@param partial_config HarpoonPartialConfig?
---@return Harpoon
function Harpoon:setup(partial_config)
    self.config = Config.merge_config(partial_config, self.config)
    self.ui:configure(self.config.settings)
    for _, lists in pairs(self.lists) do
        for name, list in pairs(lists) do
            list.config = Config.get_config(self.config, name)
        end
    end
    self._extensions:emit(Extensions.event_names.SETUP_CALLED, self.config)

    if self.hooks_setup == false then
        vim.api.nvim_create_autocmd({ "BufLeave", "VimLeavePre" }, {
            group = HarpoonGroup,
            pattern = "*",
            callback = function(ev)
                local lists = self.lists[self.config.settings.key()] or {}
                for name, list in pairs(lists) do
                    local hook = list.config[ev.event]
                    if hook then
                        local ok, err = pcall(hook, ev, list)
                        if not ok then
                            vim.notify(
                                ("harpoon: %s hook of list %s failed: %s"):format(
                                    ev.event,
                                    name,
                                    err
                                ),
                                vim.log.levels.ERROR
                            )
                        end
                    end
                end

                if ev.event == "VimLeavePre" then
                    self:sync()
                end
            end,
        })

        self.hooks_setup = true
    end

    return self
end

return Harpoon:new()
