local mocks = require "spec.wow_mocks"

describe("Modules/dataImport.lua", function()
    setup(function()
        mocks.loadAddonSources()
        dofile("Modules/dataImport.lua")
    end)

    before_each(function()
        mocks.resetSavedVars()
        _G.RCPL_DB = {}
        mocks.capturePrint()
    end)

    local function file(generatedAt)
        return { revision = 1, generatedAt = generatedAt,
            data = { players = { ["Kat-Stormrage"] = {} }, priority = { ["123"] = { H = {} } } } }
    end

    it("does nothing when the data addon is not installed", function()
        local ok, why = RCPL_DataImport_Run({})
        assert.is_false(ok)
        assert.equals("missing", why)
    end)

    it("imports a file with no earlier import", function()
        local ok = RCPL_DataImport_Run({ global = file(1000) })
        assert.is_true(ok)
        assert.is_table(RCPL_DB.players["Kat-Stormrage"])
        assert.equals("bridge", RCPL_DB.importSource)
    end)

    it("skips a file that is not newer than the last import", function()
        RCPL_DB.importedAtEpoch = 2000
        local ok, why = RCPL_DataImport_Run({ global = file(1500) })
        assert.is_false(ok)
        assert.equals("not newer", why)
    end)

    it("skips a malformed file", function()
        local ok, why = RCPL_DataImport_Run({ global = { generatedAt = 5 } })
        assert.is_false(ok)
        assert.equals("invalid", why)
    end)

    it("replaces old data like a sync does, not merges", function()
        RCPL_DB.players = { Old = {} }
        RCPL_DB.priority = {}
        RCPL_DB.importedAtEpoch = 1
        RCPL_DataImport_Run({ global = file(1000) })
        assert.is_nil(RCPL_DB.players.Old)
    end)
end)
