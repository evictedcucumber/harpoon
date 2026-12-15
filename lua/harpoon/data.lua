local uv = vim.uv

local data_path = vim.fs.joinpath(vim.fn.stdpath("data"), "harpoon")

---@param msg string
---@param level? integer
local function notify(msg, level)
    vim.notify("harpoon: " .. msg, level or vim.log.levels.ERROR)
end

local M = {}

---@param key string
---@return string
function M.key_path(key)
    return vim.fs.joinpath(data_path, vim.fn.sha256(key) .. ".json")
end

---@param list any
---@return boolean
local function is_string_list(list)
    if type(list) ~= "table" then
        return false
    end
    for index, value in pairs(list) do
        if
            type(index) ~= "number"
            or (type(value) ~= "string" and value ~= vim.NIL)
        then
            return false
        end
    end
    return true
end

--- Fills holes with vim.NIL so the list survives JSON encoding.
---@param list string[]
---@return string[]
local function fill_holes(list)
    local filled = {}
    for i = 1, table.maxn(list) do
        filled[i] = list[i] == nil and vim.NIL or list[i]
    end
    return filled
end

--- Compares encoded items by value, as the key order of encoded JSON is not stable.
---@param a string[]
---@param b string[]
---@return boolean
local function same_items(a, b)
    local function decode(item)
        local ok, decoded = pcall(vim.json.decode, item)
        return ok and decoded or item
    end
    return vim.deep_equal(vim.tbl_map(decode, a), vim.tbl_map(decode, b))
end

--- Reads and decodes a data file. A corrupt file is moved to `<path>.bad`, or `<path>.bad.<time>` if that exists.
---@param path string
---@return table? raw empty when the file is missing or corrupt, nil when it cannot be read
---@return string? err
local function read_file(path)
    if not uv.fs_stat(path) then
        return {}
    end

    local ok, contents = pcall(vim.fn.readblob, path)
    if not ok then
        return nil, contents
    end

    local decoded
    ok, decoded = pcall(vim.json.decode, contents)
    if ok and type(decoded) == "table" then
        return decoded
    end

    local bad_path = path .. ".bad"
    if uv.fs_stat(bad_path) then
        local stamped = ("%s.bad.%d"):format(path, os.time())
        bad_path = stamped
        local n = 0
        while uv.fs_stat(bad_path) do
            n = n + 1
            bad_path = ("%s.%d"):format(stamped, n)
        end
    end
    local renamed, err = uv.fs_rename(path, bad_path)
    if not renamed then
        return nil,
            ("corrupt data file could not be moved aside: %s"):format(err)
    end
    notify(("%s is corrupt, moved it to %s"):format(path, bad_path))
    return {}
end

--- Replaces `path` atomically so a crash never leaves a truncated file.
---@param path string
---@param contents string
local function write_file(path, contents)
    local tmp_path = ("%s.%d.tmp"):format(path, uv.os_getpid())
    local fd, err = uv.fs_open(tmp_path, "w", tonumber("600", 8))
    if not fd then
        error(err, 0)
    end

    local written, write_err = uv.fs_write(fd, contents)
    local _, sync_err = uv.fs_fsync(fd)
    uv.fs_close(fd)

    err = write_err or sync_err
    if not err and written ~= #contents then
        err = "short write"
    end
    if not err then
        local renamed, rename_err = uv.fs_rename(tmp_path, path)
        if renamed then
            return
        end
        err = rename_err
    end

    uv.fs_unlink(tmp_path)
    error(err, 0)
end

function M.info()
    return {
        data_path = data_path,
    }
end

--- The content of a data file.
--- @alias HarpoonRawData {[string]: {[string]: string[]}}

--- @class HarpoonData
--- @field _data {[string]: {[string]: string[]}} lists of every key read so far
--- @field _dirty {[string]: {[string]: true}} lists changed since they were last written
--- @field _unwritable {[string]: true} keys whose file could not be read and so must not be overwritten
local Data = {}

Data.__index = Data

---@return HarpoonData
function Data:new()
    return setmetatable({
        _data = {},
        _dirty = {},
        _unwritable = {},
    }, self)
end

--- Reads the lists of `key` from its file the first time they are needed.
---@param key string
---@return {[string]: string[]}
function Data:_load(key)
    if self._data[key] then
        return self._data[key]
    end

    local path = M.key_path(key)
    local raw, err = read_file(path)
    if not raw then
        self._unwritable[key] = true
        notify(
            ("cannot read %s: %s. Changes to its lists will not be saved."):format(
                path,
                err
            )
        )
        raw = {}
    end

    local lists = {}
    local raw_lists = raw[key]
    if raw_lists ~= nil and type(raw_lists) ~= "table" then
        notify(
            ("ignoring invalid data for %q in %s"):format(key, path),
            vim.log.levels.WARN
        )
        raw_lists = {}
    end

    for name, list in pairs(raw_lists or {}) do
        if type(name) == "string" and is_string_list(list) then
            lists[name] = list
        else
            notify(
                ("ignoring invalid list %q for %q in %s"):format(
                    name,
                    key,
                    path
                ),
                vim.log.levels.WARN
            )
        end
    end

    self._data[key] = lists
    return lists
end

---@param key string
---@param name string
---@return string[]
function Data:data(key, name)
    return self:_load(key)[name] or {}
end

--- Marks the list dirty when `values` differ from what was read or last updated.
---@param key string
---@param name string
---@param values string[]
function Data:update(key, name, values)
    local lists = self:_load(key)
    if self._unwritable[key] then
        return
    end

    values = fill_holes(values)
    if same_items(lists[name] or {}, values) then
        return
    end

    lists[name] = values
    self._dirty[key] = self._dirty[key] or {}
    self._dirty[key][name] = true
end

--- Merges the dirty lists of `key` into whatever its file holds now.
---@param key string
---@param lists {[string]: string[]}
---@param dirty {[string]: true}
local function write_key(key, lists, dirty)
    local path = M.key_path(key)
    local raw, err = read_file(path)
    if not raw then
        error(err, 0)
    end
    if type(raw[key]) ~= "table" then
        raw[key] = {}
    end
    for name in pairs(dirty) do
        raw[key][name] = lists[name]
    end

    vim.fn.mkdir(data_path, "p", tonumber("700", 8))
    write_file(path, vim.json.encode(raw))
end

--- Writes the lists changed since the last sync. Failed keys stay dirty.
function Data:sync()
    for key, dirty in pairs(self._dirty) do
        local ok, err = pcall(write_key, key, self._data[key], dirty)
        if ok then
            self._dirty[key] = nil
        else
            notify(("cannot save %s: %s"):format(M.key_path(key), err))
        end
    end
end

M.Data = Data

return M
