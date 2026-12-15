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
