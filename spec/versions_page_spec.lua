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
