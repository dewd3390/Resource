--Reload.lua
local env = (getgenv and getgenv()) or _G

assert(type(loadstring) == "function", "loadstring is required")
assert(type(readfile) == "function", "readfile is required")

if env.ResonanceRunning or env.ResonanceStarting then
    warn("Resonance is already running or starting")
    return
end

env.ResonanceStarting = true

local ROOT_DIR = "ProjectResonance210"
local RUNTIME_PATH = ROOT_DIR .. "/main/ResonanceRuntimeSrc.lua"

local RELOAD_PATH = "Resonance210_Obsidian_Reload.luau"
local RUNTIME_BACKUP = "Resonance210_Obsidian_Runtime.luau"

local modulePaths = {
    Interface = ROOT_DIR .. "/main/Library.lua",
    Themes = ROOT_DIR .. "/addons/ThemeManager.lua",
    Configs = ROOT_DIR .. "/addons/SaveManager.lua",
    Icons = ROOT_DIR .. "/main/Icons.lua",
}

local moduleUrls = {
    Interface = "https://raw.githubusercontent.com/deividcomsono/Obsidian/fb0b7b22604664ab94bea7c67e2a14ab1a47ec27/Library.lua",
    Themes = "https://raw.githubusercontent.com/deividcomsono/Obsidian/fb0b7b22604664ab94bea7c67e2a14ab1a47ec27/addons/ThemeManager.lua",
    Configs = "https://raw.githubusercontent.com/deividcomsono/Obsidian/fb0b7b22604664ab94bea7c67e2a14ab1a47ec27/addons/SaveManager.lua",
    Icons = "https://raw.githubusercontent.com/dewd3390/Resource/main/Icons.lua",
}

local cleanup

local function registerCleanup(fn)
    if type(fn) == "function" then
        cleanup = fn
    end
end

local function traceback(err)
    return debug and debug.traceback
        and debug.traceback(tostring(err), 2)
        or tostring(err)
end

local function ensureParentFolders(path)
    if type(makefolder) ~= "function" then
        return
    end

    local parts = {}

    for part in string.gmatch(path, "[^/\\]+") do
        table.insert(parts, part)
    end

    local current = ""

    for i = 1, #parts - 1 do
        current = (i == 1)
            and parts[i]
            or (current .. "/" .. parts[i])

        local exists = false

        if type(isfolder) == "function" then
            local ok, result = pcall(isfolder, current)
            exists = ok and result == true
        end

        if not exists then
            pcall(makefolder, current)
        end
    end
end

local function readNonEmptyFile(path)
    local ok, content = pcall(readfile, path)

    if ok and type(content) == "string" and #content > 0 then
        return content
    end

    return nil
end

local function restoreModuleFile(name, path)
    local url = assert(
        moduleUrls[name],
        "No restore URL for module: " .. tostring(name)
    )

    assert(type(writefile) == "function", "writefile is required")
    assert(game and type(game.HttpGet) == "function", "HttpGet is required")

    ensureParentFolders(path)

    local okFetch, source = pcall(function()
        return game:HttpGet(url)
    end)

    assert(
        okFetch and type(source) == "string" and #source > 0,
        "HttpGet failed for " .. name .. ": " .. tostring(source)
    )

    local okWrite, errWrite = pcall(function()
        writefile(path, source)
    end)

    assert(
        okWrite,
        "Failed to write " .. path .. ": " .. tostring(errWrite)
    )

    local verified = readNonEmptyFile(path)

    assert(verified, "Restored file verification failed: " .. path)

    return verified
end

local function loadModuleSource(name, path)
    local existing = readNonEmptyFile(path)

    if existing then
        return existing
    end

    warn(string.format(
        "[Resonance] Missing or empty module '%s' — restoring...",
        name
    ))

    local ok, restored = pcall(restoreModuleFile, name, path)

    if not ok then
        error(string.format(
            "[Resonance] Auto-restore failed for '%s': %s",
            name,
            tostring(restored)
        ), 2)
    end

    print(string.format(
        "[Resonance] Auto-restored '%s'",
        name
    ))

    return restored
end

-- Module state
local cache = {}
local loading = {}
local preloadedSources = {}

-- Forward declaration
local requireModule

-- Icon injection
local function injectIcons(library)
    local icons = requireModule("Icons")

    assert(
        type(icons.GetAsset) == "function",
        "Icons.GetAsset is missing"
    )

    assert(
        type(library.SetIconModule) == "function",
        "Library.SetIconModule is missing"
    )

    library:SetIconModule(icons)

    print("[Resonance] Lucide Icons injected successfully")
end

-- Module loader
requireModule = function(name)
    assert(type(name) == "string", "Module name must be a string")

    if cache[name] then
        return cache[name]
    end

    local path = assert(
        modulePaths[name],
        "Unknown module: " .. tostring(name)
    )

    assert(
        not loading[name],
        "Circular module dependency: " .. tostring(name)
    )

    loading[name] = true

    local ok, result = pcall(function()
        local source = preloadedSources[name]
            or loadModuleSource(name, path)

        local chunk, err = loadstring(
            source,
            "@Obsidian/" .. name
        )

        assert(chunk, err)

        return chunk(requireModule)
    end)

    loading[name] = nil

    assert(
        ok,
        "Failed to load " .. name .. ": " .. tostring(result)
    )

    assert(
        type(result) == "table",
        "Module " .. name .. " did not return a table"
    )

    if name == "Interface" then
        injectIcons(result)
    end

    cache[name] = result

    return result
end

local ok, result = xpcall(function()

    -- 1. Validate Runtime
    local runtimeSource = assert(
        readNonEmptyFile(RUNTIME_PATH),
        "[Resonance] Missing or empty runtime: " .. RUNTIME_PATH
    )

    -- 2. Preload Modules
    for name, path in pairs(modulePaths) do
        preloadedSources[name] = loadModuleSource(name, path)
    end

    -- 3. Generate Reload Loader
    local reloadEnabled = false

    if type(writefile) == "function" then
        local writeOK = pcall(function()

            --writefile(RUNTIME_BACKUP, runtimeSource)
            --local reloadSource = game:HttpGet("https://raw.githubusercontent.com/dewd3390/Resource/refs/heads/main/Reload.lua")
            --assert(type(reloadSource) == "string" and #reloadSource > 0,"[Resonance] Failed to download Reload.lua")

           -- writefile(RELOAD_PATH, reloadSource)
            --assert(readNonEmptyFile(RELOAD_PATH),)
        end)

        reloadEnabled = writeOK
    end

    -- 4. Compile Runtime
    local chunk, err = loadstring(
        runtimeSource,
        "@Resonance/v2.10"
    )

    assert(chunk, err)

    print("[Resonance] Initializing v2.10")

    -- 5. Execute Runtime
    return chunk(
        requireModule,
        reloadEnabled and RELOAD_PATH or nil,
        registerCleanup
    )

end, traceback)

-- 6. Finalize
env.ResonanceStarting = false

if not ok then
    if cleanup then
        pcall(cleanup)
    end

    env.ResonanceRunning = false

    warn("[Resonance] Initialization failed: " .. tostring(result))

    return nil
end

return result
