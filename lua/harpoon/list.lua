local Logger = require("harpoon.logger")
local Extensions = require("harpoon.extensions")

---math.type is missing in LuaJIT.
---@param n any
---@return boolean
local function is_integer(n)
    return type(n) == "number" and n % 1 == 0
end

---@param arr any[]
---@param previous_length integer
---@return integer
local function determine_length(arr, previous_length)
    for i = previous_length, 1, -1 do
        if arr[i] ~= nil then
            return i
        end
    end
    return 0
end

--- @class HarpoonNavOptions
--- @field ui_nav_wrap? boolean

---@param items any[]
---@param length integer number of slots to search
---@param element any
---@param equals fun(a: any, b: any): boolean
---@return integer index of the element, or -1
local function index_of(items, length, element, equals)
    for i = 1, length do
        if equals(element, items[i]) then
            return i
        end
    end
    return -1
end

---@param arr any[]
---@param value any
---@return number
local function prepend_to_array(arr, value)
    local idx = 1
    local prev = value
    while true do
        local curr = arr[idx]
        arr[idx] = prev
        if curr == nil then
            break
        end
        prev = curr
        idx = idx + 1
    end
    return idx
end

---@param context any
---@return boolean
local function is_valid_context(context)
    return type(context) == "table"
        and is_integer(context.row)
        and context.row >= 1
        and is_integer(context.col)
        and context.col >= 0
end

--- @class HarpoonList
--- @field config HarpoonPartialConfigItem
--- @field name string
--- @field _length integer
--- @field _index integer
--- @field items HarpoonListItem[]
--- @field _undecodable string[] encoded items that could not be decoded, kept so they are not erased from the data file
local HarpoonList = {}

HarpoonList.__index = HarpoonList

---@param config HarpoonPartialConfigItem
---@param name string
---@param items HarpoonListItem[]
---@return HarpoonList
function HarpoonList:new(config, name, items)
    return setmetatable({
        items = items,
        config = config,
        name = name,
        _length = table.maxn(items),
        _index = 1,
        _undecodable = {},
    }, self)
end

---@return integer
function HarpoonList:length()
    return self._length
end

function HarpoonList:clear()
    self.items = {}
    self._undecodable = {}
    self._length = 0
    Extensions.extensions:emit(Extensions.event_names.LIST_CHANGE)
end

---@param idx integer
---@param item? HarpoonListItem defaults to the current buffer
function HarpoonList:replace_at(idx, item)
    if not is_integer(idx) or idx < 1 then
        error("HarpoonList:replace_at: idx must be an integer >= 1")
    end

    item = item or self.config.create_list_item(self.config)
    if item == nil then
        return
    end

    local current_idx =
        index_of(self.items, self._length, item, self.config.equals)
    self.items[idx] = item
    if current_idx ~= -1 and current_idx ~= idx then
        self.items[current_idx] = nil
    end

    if idx > self._length then
        self._length = idx
    else
        self._length = determine_length(self.items, self._length)
    end

    Extensions.extensions:emit(
        Extensions.event_names.REPLACE,
        { list = self, item = item, idx = idx }
    )
end

---@param item? HarpoonListItem defaults to the current buffer
---@return HarpoonList
function HarpoonList:add(item)
    item = item or self.config.create_list_item(self.config)
    if item == nil then
        return self
    end

    local index = index_of(self.items, self._length, item, self.config.equals)
    Logger:log("HarpoonList:add", { item = item, index = index })

    if index == -1 then
        local idx = 1
        while self.items[idx] ~= nil do
            idx = idx + 1
        end

        self.items[idx] = item
        self._length = math.max(self._length, idx)

        Extensions.extensions:emit(
            Extensions.event_names.ADD,
            { list = self, item = item, idx = idx }
        )
    end

    return self
end

---@param item? HarpoonListItem defaults to the current buffer
---@return HarpoonList
function HarpoonList:prepend(item)
    item = item or self.config.create_list_item(self.config)
    if item == nil then
        return self
    end

    local index = index_of(self.items, self._length, item, self.config.equals)
    Logger:log("HarpoonList:prepend", { item = item, index = index })
    if index == -1 then
        local stop_idx = prepend_to_array(self.items, item)
        if stop_idx > self._length then
            self._length = stop_idx
        end

        Extensions.extensions:emit(
            Extensions.event_names.ADD,
            { list = self, item = item, idx = 1 }
        )
    end

    return self
end

---@param item? HarpoonListItem defaults to the current buffer
---@return HarpoonList
function HarpoonList:remove(item)
    item = item or self.config.create_list_item(self.config)
    if item == nil then
        return self
    end

    return self:remove_at(
        index_of(self.items, self._length, item, self.config.equals)
    )
end

---@param index integer
---@return HarpoonList
function HarpoonList:remove_at(index)
    local item = self.items[index]
    if item then
        Logger:log("HarpoonList:remove_at", { item = item, index = index })
        self.items[index] = nil
        if index == self._length then
            self._length = determine_length(self.items, self._length)
        end
        Extensions.extensions:emit(
            Extensions.event_names.REMOVE,
            { list = self, item = item, idx = index }
        )
    end
    return self
end

---@param index integer
---@return HarpoonListItem?
function HarpoonList:get(index)
    return self.items[index]
end

---@param value string
---@return HarpoonListItem? item
---@return integer? index
function HarpoonList:get_by_value(value)
    local index = index_of(
        self.items,
        self._length,
        value,
        function(element, item)
            return item ~= nil and element == item.value
        end
    )
    if index == -1 then
        return nil
    end
    return self.items[index], index
end

--- Replaces the list with the edited menu lines, emitting LIST_CHANGE if the
--- displayed list differs.
---@param displayed string[]
function HarpoonList:resolve_displayed(displayed)
    local old_display = self:display()
    local old_length = self._length

    local slots_by_line = {}
    for i = old_length, 1, -1 do
        local line = old_display[i]
        slots_by_line[line] = slots_by_line[line] or {}
        table.insert(slots_by_line[line], i)
    end

    local new_list = {}
    for i, line in ipairs(displayed) do
        if vim.trim(line) ~= "" then
            local slots = slots_by_line[line]
            -- a line repeated by the user reuses the last slot, so equals drops it
            local slot = slots
                and (#slots > 1 and table.remove(slots) or slots[1])
            local item = slot and self.items[slot]
                or self.config.create_list_item(self.config, line)
            if
                item ~= nil
                and index_of(new_list, i - 1, item, self.config.equals)
                    == -1
            then
                new_list[i] = item
            end
        end
    end

    self.items = new_list
    self._length = determine_length(new_list, #displayed)

    local changed = self._length ~= old_length
    local new_display = self:display()
    for i = 1, self._length do
        changed = changed or new_display[i] ~= old_display[i]
    end
    if changed then
        Extensions.extensions:emit(Extensions.event_names.LIST_CHANGE)
    end
end

---@param index integer
---@param options? HarpoonListFileOptions
function HarpoonList:select(index, options)
    local item = self.items[index]
    if item or self.config.select_with_nil then
        self._index = index
        Extensions.extensions:emit(
            Extensions.event_names.SELECT,
            { list = self, item = item, idx = index }
        )
        self.config.select(item, self, options)
    end
end

--- Selects the nearest item in direction {dir}, skipping empty slots unless
--- `select_with_nil` is set.
--- @param dir 1|-1
--- @param wrap boolean?
function HarpoonList:_step(dir, wrap)
    local idx = math.max(0, math.min(self._index, self._length + 1))
    for _ = 1, self._length do
        idx = idx + dir
        if idx < 1 or idx > self._length then
            if not wrap then
                return
            end
            idx = idx < 1 and self._length or 1
        end
        if self.items[idx] ~= nil or self.config.select_with_nil then
            self:select(idx)
            return
        end
    end
end

--- @param opts? HarpoonNavOptions
function HarpoonList:next(opts)
    self:_step(1, (opts or {}).ui_nav_wrap)
end

--- @param opts? HarpoonNavOptions
function HarpoonList:prev(opts)
    self:_step(-1, (opts or {}).ui_nav_wrap)
end

--- @return string[]
function HarpoonList:display()
    local out = {}
    for i = 1, self._length do
        local v = self.items[i]
        out[i] = v == nil and "" or self.config.display(v)
    end

    return out
end

--- Encodes to a dense array, with vim.NIL for empty slots. Items that could
--- not be decoded are appended unchanged.
--- @return (string|vim.NIL)[]
function HarpoonList:encode()
    local out = {}
    for i = 1, self._length do
        local item = self.items[i]
        out[i] = item == nil and vim.NIL or self.config.encode(item)
    end
    vim.list_extend(out, self._undecodable)

    return out
end

--- Items that cannot be decoded are kept aside, hidden from the list.
--- @param list_config HarpoonPartialConfigItem
--- @param name string
--- @param items (string|vim.NIL)[]
--- @return HarpoonList
function HarpoonList.decode(list_config, name, items)
    local list_items = {}
    local undecodable = {}
    for k = 1, table.maxn(items) do
        local encoded = items[k]
        if encoded ~= nil and encoded ~= vim.NIL then
            local ok, item = pcall(list_config.decode, encoded)
            if ok and type(item) == "table" and item.value ~= nil then
                if not is_valid_context(item.context) then
                    item.context = { row = 1, col = 0 }
                end
                list_items[k] = item
            else
                Logger:log("HarpoonList.decode: keeping aside item", k, encoded)
                table.insert(undecodable, encoded)
            end
        end
    end

    local list = HarpoonList:new(list_config, name, list_items)
    list._undecodable = undecodable
    return list
end

return HarpoonList
