-- spec/sims_only_spec.lua
--
-- A team with only sim gains (#129), as a team on Council can have: the Sync
-- app's import is saved, and the raid leader shares it with the group.

local mocks = require "spec.wow_mocks"

local LEADER, KAT = "Lead-Stormrage", "Kat-Stormrage"
local TEAM = { id = 7, name = "Council" }

local function data(gain)
    return { team = TEAM, players = {}, priority = {},
        sims = { H = { gains = { ["100"] = { [KAT] = gain } } }, M = { gains = {} } } }
end

describe("a team with only sim gains (#129)", function()
    local me, handlers, sent, printed, prioSync

    setup(function()
        mocks.loadAddonSources()
        dofile("Modules/dataImport.lua")
        -- Just enough of RCLootCouncil and a two-player party to load prioSync.
        local sync = {
            SetEnabledState = function() end, ScheduleTimer = function() end, CancelTimer = function() end,
            RegisterEvent = function() end,
        }
        local services = {
            ["Services.Comms"] = {
                GetSender = function() return function(_, target, command, ...)
                    sent[#sent + 1] = { target = target, command = command, data = { ... } }
                end end,
                BulkSubscribe = function(_, _, map) handlers = map end,
            },
            ["Data.Player"] = { Get = function(_, name) return name end },
            ["Services.CommsRestrictions"] = { IsRestricted = function() return false end },
        }
        local rc = {
            Require = function(name) return services[name] end,
            Utils = { UnitName = function(_, unit)
                if unit == "player" then return me end
                return me == LEADER and KAT or LEADER
            end },
            GetModule = function() return { NewModule = function() return sync end } end,
        }
        _G.LibStub = function() return { GetAddon = function() return rc end } end
        _G.IsInRaid = function() return false end
        _G.IsInGroup = function() return true end
        _G.GetNumGroupMembers = function() return 2 end
        _G.UnitIsGroupLeader = function(unit) return (unit == "player") == (me == LEADER) end
        _G.UnitIsUnit = function(a, b) return a == b end
        dofile("Modules/prioSync.lua")
        sync:OnInitialize()
        prioSync = sync
    end)

    teardown(function()
        for _, name in ipairs({ "LibStub", "IsInRaid", "IsInGroup", "GetNumGroupMembers", "UnitIsGroupLeader",
            "UnitIsUnit" }) do _G[name] = nil end
    end)

    before_each(function()
        mocks.resetSavedVars()
        _G.RCPL_DB = {}
        sent, printed = {}, mocks.capturePrint()
    end)

    -- The leader imports and shares; then we become `who`, with nothing saved.
    local function shareTo(who, import)
        me = LEADER
        assert.is_true(RCPL_DataImport_Run({ global = { generatedAt = time(), data = import } }))
        prioSync:Broadcast("test")
        me = who
        _G.RCPL_DB = {}
        for k in pairs(printed) do printed[k] = nil end
    end

    local function deliver()
        for _, m in ipairs(sent) do handlers[m.command](m.data, LEADER) end
    end

    it("is saved from a Sync import, replacing the team's older lists", function()
        RCPL_Data_SaveImportedData({ team = TEAM, players = { [KAT] = {} }, priority = { ["100"] = { H = { KAT } } } }, "sync")
        RCPL_DB.importedAtEpoch, RCPL_DB.teams["7"].importedAtEpoch = 1, 1

        assert.is_true(RCPL_DataImport_Run({ global = { generatedAt = 1000, data = data(1.5) } }))
        assert.equals(1.5, RCPL_Data_SimGain(KAT, 100, "H"))
        assert.same({}, RCPL_DB.priority)
        assert.truthy(printed[1][1]:find("sim gains only", 1, true))
    end)

    it("is still refused with no gains at all, and leaves saved data alone", function()
        RCPL_Data_SaveImportedData(data(1.5), "bridge")
        RCPL_DB.teams["7"].importedAtEpoch = 1
        local empty = data(nil)
        empty.sims.H.outOfDate = { KAT }
        empty.sims.H.otherSpecs = { ["100"] = { [KAT] = {} } }

        local ok, why = RCPL_DataImport_Run({ global = { generatedAt = 1000, data = empty } })
        assert.is_false(ok)
        assert.equals("invalid", why)
        assert.equals(1.5, RCPL_Data_SimGain(KAT, 100, "H"))
    end)

    it("reaches a raider in the group, once, and again when a gain changes", function()
        shareTo(KAT, data(1.5))
        for _, m in ipairs(sent) do assert.are_not.equal("prio_data", m.command) end
        deliver()
        assert.equals("7", (RCPL_Data_ShownTeam()))
        assert.equals(1.5, RCPL_Data_SimGain(KAT, 100, "H"))
        deliver()
        assert.equals(1, #printed)

        sent[1].data[1] = data(2.5)
        deliver()
        assert.equals(2.5, RCPL_Data_SimGain(KAT, 100, "H"))
    end)

    it("is left alone, quietly, by someone with no sim in it", function()
        shareTo("Helper-Stormrage", data(1.5))
        deliver()
        assert.is_nil(RCPL_Data_Team("7"))
        assert.equals(0, #printed)
    end)

    it("clears the team's old lists for a raider with no sim who has the team saved", function()
        shareTo("Helper-Stormrage", data(1.5))
        RCPL_Data_SaveImportedData({ team = TEAM, players = { ["Helper-Stormrage"] = {} },
            priority = { ["100"] = { H = { "Helper-Stormrage" } } } }, "sync")
        deliver()
        assert.same({}, RCPL_DB.priority)
        assert.same({}, RCPL_DB.players)
    end)

    it("still goes as data plus sims when the team has lists", function()
        local full = data(1.5)
        full.players = { [KAT] = { helm = { bis = { 100 } } } }
        shareTo(KAT, full)
        assert.equals("prio_data", sent[1].command)
        assert.is_nil(sent[1].data[1].sims)
        deliver()
        assert.is_table(RCPL_DB.players[KAT])
        assert.equals(1.5, RCPL_Data_SimGain(KAT, 100, "H"))
    end)
end)
