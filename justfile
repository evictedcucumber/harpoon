set shell := ["bash", "-euo", "pipefail", "-c"]

# List recipes
default:
    @just --list

# Format Lua sources
fmt:
    stylua lua/

# Lint Lua sources
lint:
    luacheck lua/

# Check formatting and lint
check:
    stylua --check lua/
    luacheck lua/
