vim.api.nvim_create_user_command("Harpoon", function(opts)
    require("harpoon.command").run(opts.fargs)
end, {
    nargs = "+",
    desc = "Harpoon: add, remove, menu, select, next, prev, clear, prune, pick",
    complete = function(arglead, cmdline)
        if cmdline:match("^%S+%s+%S*$") then
            return require("harpoon.command").complete(arglead)
        end
        return {}
    end,
})

-- Default links; a colorscheme that defines these groups wins.
local function set_highlights()
    for group, link in pairs({
        HarpoonNormal = "NormalFloat",
        HarpoonBorder = "FloatBorder",
        HarpoonTitle = "FloatTitle",
        HarpoonCurrentFile = "CursorLineNr",
    }) do
        vim.api.nvim_set_hl(0, group, { link = link, default = true })
    end
end

set_highlights()
vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("HarpoonHighlights", {}),
    callback = set_highlights,
})
