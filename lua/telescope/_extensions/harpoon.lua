return require("telescope").register_extension({
    exports = {
        marks = require("telescope._extensions.marks"),
    },
})
