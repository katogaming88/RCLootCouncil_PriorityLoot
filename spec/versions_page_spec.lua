-- spec/versions_page_spec.lua
--
-- RCPL_VersionCheck_Rows (#114): the word shown beside each person's version.

local mocks = require "spec.wow_mocks"

describe("RCPL_VersionCheck_Rows", function()
    setup(function()
        mocks.loadAddonSources()
        _G.RCLootCouncil_PriorityLoot = {}
        _G.RCPL_HubPages = {}
        dofile("Modules/versionsPage.lua")
    end)

    it("says up to date, older, newer, waiting and no addon found", function()
        RCPL_VersionCheck_Reset("Me", "1.2.3")
        RCPL_VersionCheck_SeedWaiting("Same-R")
        RCPL_VersionCheck_SeedWaiting("Old-R")
        RCPL_VersionCheck_SeedWaiting("New-R")
        RCPL_VersionCheck_SeedWaiting("Late-R")
        RCPL_VersionCheck_SeedWaiting("None-R")
        RCPL_VersionCheck_UpdateRow("Same-R", "1.2.3")
        RCPL_VersionCheck_UpdateRow("Old-R", "1.2.0")
        RCPL_VersionCheck_UpdateRow("New-R", "1.10.0")
        local words = {}
        for _, r in ipairs(RCPL_VersionCheck_Rows()) do words[r.name] = r.word end
        assert.are.equal("you", words["Me"])
        assert.are.equal("up to date", words["Same-R"])
        assert.are.equal("older", words["Old-R"])
        assert.are.equal("newer than yours", words["New-R"])
        assert.are.equal("waiting...", words["Late-R"])
        RCPL_VersionCheck_MarkMissing()
        words = {}
        for _, r in ipairs(RCPL_VersionCheck_Rows()) do words[r.name] = r.word end
        assert.are.equal("no addon found", words["None-R"])
        assert.are.equal("no addon found", words["Late-R"])
    end)
end)

describe("RCPL_CompareVersions (#137)", function()
    setup(function()
        _G.RCPL_HubPages = {}
        dofile("Modules/versionsPage.lua")
    end)

    it("counts beta numbers and ignores a leading v", function()
        for _, c in ipairs({
            { "v1.0.0-beta.26", "v1.0.0-beta.27", -1 },
            { "1.0.0-beta.10", "1.0.0-beta.9", 1 },
            { "1.0.0-beta.27", "v1.0.0-beta.27", 0 },
            { "1.0.0-beta.27", "1.0.0", -1 },
            { "1.0.0", "1.0.1-beta.1", -1 },
            { "v0.7.6", "1.0.0-beta.1", -1 },
        }) do
            assert.are.equal(c[3], RCPL_CompareVersions(c[1], c[2]), c[1] .. " vs " .. c[2])
            assert.are.equal(-c[3], RCPL_CompareVersions(c[2], c[1]), c[2] .. " vs " .. c[1])
        end
        assert.is_nil(RCPL_CompareVersions("@project-version@", "1.0.0"))
    end)

    it("shows the right word for each beta", function()
        RCPL_VersionCheck_Reset("Me", "v1.0.0-beta.27")
        RCPL_VersionCheck_UpdateRow("Old", "v1.0.0-beta.26")
        RCPL_VersionCheck_UpdateRow("Zip", "1.0.0-beta.27")
        RCPL_VersionCheck_UpdateRow("New", "v1.0.0-beta.28")
        local rows = RCPL_VersionCheck_Rows()
        assert.are.equal("older", rows[2].word)
        assert.are.equal("up to date", rows[3].word)
        assert.are.equal("newer than yours", rows[4].word)
    end)
end)

describe("Check the guild (#121)", function()
    local addon
    setup(function()
        mocks.loadAddonSources()
        addon = {}
        for _, m in ipairs({ "SetEnabledState", "SendCommMessage", "CancelTimer", "ScheduleTimer" }) do
            addon[m] = function() end
        end
        _G.LibStub = function()
            return { GetAddon = function() end, NewAddon = function() return addon end }
        end
        _G.SlashCmdList = _G.SlashCmdList or {}
        _G.C_AddOns = { GetAddOnMetadata = function() return "v1.0.0-beta.26" end }
        _G.RCPL_HubPages = {}
        dofile("Core.lua")
        dofile("Modules/versionsPage.lua")
        _G.UnitName = function() return "Me" end
        _G.IsInGuild = function() return true end
        _G.Ambiguate = function(name) return (name:gsub("%-Home$", "")) end
        local roster = {
            { "Me-Home", true, "WARLOCK" }, { "Near-Home", true, "MAGE" },
            { "Far-Away", true, "PRIEST" }, { "Gone-Home", false, "ROGUE" },
        }
        _G.GetNumGuildMembers = function() return #roster end
        _G.GetGuildRosterInfo = function(i)
            local m = roster[i]
            return m[1], nil, nil, nil, nil, nil, nil, nil, m[2], nil, m[3]
        end
    end)
    teardown(function()
        for _, g in ipairs({ "LibStub", "C_AddOns", "UnitName", "IsInGuild", "Ambiguate", "GetNumGuildMembers", "GetGuildRosterInfo" }) do
            _G[g] = nil
        end
    end)

    it("keeps each guildie's class, on one row even after they reply", function()
        addon:StartVersionCheck("guild")
        -- A reply from your own realm arrives without the realm.
        addon:OnVersionCheckMessage("RCPL_Chk", "1.0.0", "GUILD", "Near")
        local rows = RCPL_VersionCheck_Rows()
        assert.are.equal(3, #rows)
        assert.are.equal("Near", rows[2].name)
        assert.are.equal("1.0.0", rows[2].version)
        assert.are.equal("MAGE", rows[2].class)
        assert.are.equal("Far-Away", rows[3].name)
        assert.are.equal("PRIEST", rows[3].class)
    end)

    it("says once at login that a guildie has a newer beta (#137)", function()
        local real, said = _G.print, {}
        _G.print = function(text) said[#said + 1] = text end
        addon:OnVersionReceived("RCPL_Ver", "v1.0.0-beta.25", "GUILD", "Old")
        assert.are.equal(0, #said)
        addon:OnVersionReceived("RCPL_Ver", "v1.0.0-beta.27", "GUILD", "New")
        addon:OnVersionReceived("RCPL_Ver", "v1.0.0-beta.27", "GUILD", "New2")
        _G.print = real
        assert.are.equal(1, #said)
        assert.is_truthy(said[1]:find("v1.0.0-beta.27", 1, true))
    end)
end)
