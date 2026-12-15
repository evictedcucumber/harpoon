local HarpoonGroup = require("harpoon.autocmd")

local M = {}

-- the buffer name must be unique: several ui objects (e.g. while developing
-- harpoon) would otherwise make nvim_buf_set_name fail
local menu_count = 0

---@param bufnr number
function M.setup_autocmds_and_keymaps(bufnr)
    menu_count = menu_count + 1
    vim.api.nvim_buf_set_name(bufnr, "__harpoon-menu__" .. menu_count)

    vim.bo[bufnr].filetype = "harpoon"
    vim.bo[bufnr].buftype = "acwrite"
    vim.bo[bufnr].bufhidden = "wipe"

    local function toggle(key)
        require("harpoon").logger:log("toggle by keymap '" .. key .. "'")
        require("harpoon").ui:toggle_quick_menu()
    end

    vim.keymap.set("n", "q", function()
        toggle("q")
    end, { buffer = bufnr, silent = true, desc = "Harpoon: close menu" })

    vim.keymap.set("n", "<Esc>", function()
        toggle("Esc")
    end, { buffer = bufnr, silent = true, desc = "Harpoon: close menu" })

    vim.keymap.set("n", "<CR>", function()
        require("harpoon").logger:log("select by keymap '<CR>'")
        require("harpoon").ui:select_menu_item()
    end, { buffer = bufnr, silent = true, desc = "Harpoon: select item" })

    vim.api.nvim_create_autocmd("BufWriteCmd", {
        group = HarpoonGroup,
        buffer = bufnr,
        callback = function()
            require("harpoon").ui:save()
            vim.bo[bufnr].modified = false
            vim.schedule(function()
                require("harpoon").logger:log("toggle by BufWriteCmd")
                require("harpoon").ui:toggle_quick_menu()
            end)
        end,
    })

    vim.api.nvim_create_autocmd("BufLeave", {
        group = HarpoonGroup,
        buffer = bufnr,
        callback = function()
            require("harpoon").logger:log("toggle by BufLeave")
            require("harpoon").ui:toggle_quick_menu()
        end,
    })
end

return M
