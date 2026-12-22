-- Modules/log.lua
-- Centralised logging for RCLootCouncil_PriorityLoot.
--
-- API:
--   RCPL_Log.debug(fmt, ...)  -- only emitted to chat when RCPL_DB.debug = true
--   RCPL_Log.info(fmt, ...)
--   RCPL_Log.warn(fmt, ...)
--   RCPL_Log.error(fmt, ...)
--
-- Every call records into a ring buffer regardless of debug state, so
-- /rcpl log show can replay the recent history even when debug is off. The
-- buffer lives in RCPL_DB.log (SavedVariables), the same approach the base
-- RCLootCouncil addon's own Log class uses (Log:InitLogging binds its
-- buffer straight to a SavedVariables table) -- so entries survive /reload
-- and logout, and can be inspected after the fact without needing debug
-- mode turned on ahead of time, mid-raid, before the bug happens.
--
-- Persisted state lives in RCPL_DB.debug (boolean) and is toggled by
-- /rcpl debug. Defaults to false.

local PREFIX        = "|cFF00FF00[RCPL]|r"
local MAX_ENTRIES   = 500
local LEVEL_COLORS  = {
    DEBUG = "|cFFAAAAAA",
    INFO  = "|cFF00FF00",
    WARN  = "|cFFFFCC00",
    ERROR = "|cFFFF4444",
}

-- SavedVariables are already loaded into the RCPL_DB global by the time any
-- addon file executes, so this table reference is stable for the rest of
-- the session -- Core.lua's own OnInitialize does the same lazy-init dance
-- for RCPL_DB's other fields, just later (log.lua loads first, per the
-- .toc, since Core.lua wants RCPL_Log available immediately).
if type(RCPL_DB) ~= "table" then RCPL_DB = {} end
if type(RCPL_DB.log) ~= "table" then RCPL_DB.log = {} end
local entries = RCPL_DB.log

local Log = {}

local function formatMessage(fmt, ...)
    if select("#", ...) == 0 then return tostring(fmt) end
    local ok, result = pcall(string.format, fmt, ...)
    if ok then return result end
    return tostring(fmt)
end

local function record(level, message)
    local entry = { ts = (GetServerTime and GetServerTime()) or (time and time()) or 0,
                    level = level, message = message }
    entries[#entries + 1] = entry
    if #entries > MAX_ENTRIES then table.remove(entries, 1) end
    return entry
end

local function debugEnabled()
    return type(RCPL_DB) == "table" and RCPL_DB.debug == true
end

local function emit(level, fmt, ...)
    local message = formatMessage(fmt, ...)
    record(level, message)
    if level == "DEBUG" and not debugEnabled() then return end
    local color = LEVEL_COLORS[level] or "|cFFFFFFFF"
    print(PREFIX .. " " .. color .. "[" .. level .. "]|r " .. message)
end

function Log.debug(fmt, ...) emit("DEBUG", fmt, ...) end
function Log.info(fmt, ...)  emit("INFO",  fmt, ...) end
function Log.warn(fmt, ...)  emit("WARN",  fmt, ...) end
function Log.error(fmt, ...) emit("ERROR", fmt, ...) end

function Log.GetEntries()
    return entries
end

function Log.Clear()
    for i = #entries, 1, -1 do entries[i] = nil end
end

function Log.IsDebugOn()
    return debugEnabled()
end

function Log.SetDebug(enabled)
    if type(RCPL_DB) ~= "table" then RCPL_DB = {} end
    RCPL_DB.debug = (enabled and true) or false
    return RCPL_DB.debug
end

function Log.ToggleDebug()
    return Log.SetDebug(not debugEnabled())
end

local function formatLine(entry)
    local color = LEVEL_COLORS[entry.level] or "|cFFFFFFFF"
    return string.format("[%s] %s[%s]|r %s",
        date("%H:%M:%S", entry.ts), color, entry.level, entry.message)
end

function Log.DumpToChat(limit)
    if #entries == 0 then
        print(PREFIX .. " no log entries.")
        return
    end
    local start = 1
    if type(limit) == "number" and limit > 0 and limit < #entries then
        start = #entries - limit + 1
    end
    print(string.format("%s log dump (%d entries)", PREFIX, #entries - start + 1))
    for i = start, #entries do
        print(formatLine(entries[i]))
    end
end

-- Opens the Log page of the Raid Hub window (Modules/hubWindow.lua).
-- CreateFrame only fails to exist outside a live WoW client (the busted
-- test harness, which doesn't mock the frame API -- see spec/wow_mocks.lua),
-- where a chat dump is the only option anyway.
function Log.Show()
    if type(CreateFrame) ~= "function" or not RCPL_ShowHub then
        Log.DumpToChat()
        return
    end
    RCPL_ShowHub("log")
end

_G.RCPL_Log = Log
