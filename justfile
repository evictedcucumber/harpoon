set shell := ["bash", "-euo", "pipefail", "-c"]

# List recipes
default:
    @just --list

# Format Lua sources
fmt:
    stylua lua/ plugin/

# Lint Lua sources
lint:
    luacheck lua/ plugin/

# Check formatting and lint
check:
    stylua --check lua/ plugin/
    luacheck lua/ plugin/
