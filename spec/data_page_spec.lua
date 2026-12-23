-- spec/data_page_spec.lua
--
-- The Priority data page's check state (RCPL_SyncStatus_*) and the pasted
-- export import (RCPL_ImportString), both free of frames (#112).

local mocks = require "spec.wow_mocks"

describe("Priority data page", function()
    setup(function()
        mocks.loadAddonSources()
        dofile("Libs/LibJSON.lua")
        _G.StaticPopupDialogs = {}
        _G.StaticPopup_Show = function() end
        _G.RCPL_HubPages = {}
        dofile("Modules/importFrame.lua")
        dofile("Modules/dataPage.lua")
    end)

    before_each(function()
        mocks.resetSavedVars()
        mocks.capturePrint()
    end)

    it("counts who has the addon, who matches, and who has an older copy", function()
        RCPL_SyncStatus_Reset({ "A-X", "B-X", "C-X", "D-X" })
        RCPL_SyncStatus_UpdateRow("A-X", "match")
        RCPL_SyncStatus_UpdateRow("B-X", "different", 1, 1, "2026-12-15 14:05")
        RCPL_SyncStatus_UpdateRow("C-X", "missing")
        local have, same, older, waiting = RCPL_SyncStatus_Summary()
        assert.are.equal(3, have)
        assert.are.equal(1, same)
        assert.are.same({ "B-X", "C-X" }, older)
        assert.is_true(waiting)   -- D has not answered yet
        RCPL_SyncStatus_MarkMissing()
        local _, _, _, stillWaiting = RCPL_SyncStatus_Summary()
        assert.is_false(stillWaiting)
        have = RCPL_SyncStatus_Summary()
        assert.are.equal(3, have) -- no reply = no addon, not counted
    end)

    it("refuses an empty paste", function()
        local ok, msg = RCPL_ImportString("   ")
        assert.is_false(ok)
        assert.is_truthy(msg:find("No data entered"))
    end)
end)
