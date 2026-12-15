<div align="center">

# Harpoon

<img alt="Harpoon" height="280" src="/assets/harpoon-icon.png" />
</div>

A fork of [ThePrimeagen/harpoon](https://github.com/ThePrimeagen/harpoon) (harpoon2), maintained by evictedcucumber.

Mark the files you work on most and jump to them with a single key.

## Features

- Mark the current file, or pick from a menu you edit like a buffer.
- Jump to a mark by number, or cycle to the next and previous one.
- Marks are saved per project and restored with the cursor position.
- Any number of named lists, with custom actions beyond opening files.
- Optional [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim) picker.

## Requirements

- Neovim >= 0.12
- Optional: telescope.nvim, for `:Telescope harpoon marks`

## Installation

With `vim.pack`:

```lua
vim.pack.add({ "https://github.com/evictedcucumber/harpoon" })
```

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
    "evictedcucumber/harpoon",
    config = function()
        require("harpoon"):setup()
    end,
}
```

`setup` must be called with a colon: `require("harpoon"):setup()`.

## Setup

```lua
local harpoon = require("harpoon")
harpoon:setup()

vim.keymap.set("n", "<leader>a", function() harpoon:list():add() end)
vim.keymap.set("n", "<C-e>", function() harpoon.ui:toggle_quick_menu(harpoon:list()) end)

vim.keymap.set("n", "<C-h>", function() harpoon:list():select(1) end)
vim.keymap.set("n", "<C-t>", function() harpoon:list():select(2) end)
vim.keymap.set("n", "<C-n>", function() harpoon:list():select(3) end)
vim.keymap.set("n", "<C-s>", function() harpoon:list():select(4) end)

vim.keymap.set("n", "<C-S-P>", function() harpoon:list():prev() end)
vim.keymap.set("n", "<C-S-N>", function() harpoon:list():next() end)
```

See `:help harpoon` for configuration, lists, extensions and the Telescope picker.

## Credits

Originally created by ThePrimeagen and contributors.

## License

MIT, see [LICENSE](LICENSE).
