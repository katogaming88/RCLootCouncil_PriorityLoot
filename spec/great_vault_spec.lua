require "spec.wow_mocks"
dofile("Modules/greatVault.lua")

local function env(now)
    return {
        now = now or 1000, secondsToReset = 500,
        isCurrency = function(r) return r.type == "cur" end,
        itemLink = function(d) return "link" .. d end,
        itemIlvl = function() return 639 end,
        exampleIlvl = function() return 626 end,
    }
end

local acts = {
    { type = 3, index = 1, threshold = 2, progress = 2, id = 1,
      rewards = { { type = "item", id = 10, itemDBID = "a" }, { type = "cur", id = 3, quantity = 5, itemDBID = "b" } } },
    { type = 3, index = 2, threshold = 4, progress = 1, id = 2, rewards = {} },
}

describe("Great Vault", function()
    it("records slots and offered items", function()
        local r = RCPL_Vault_Snapshot(nil, acts, env())
        assert.is_true(r.slots[1].unlocked)
        assert.is_false(r.slots[2].unlocked)
        assert.equals(626, r.slots[1].ilvl)
        assert.equals(2, #r.items)
        assert.equals("linka", r.items[1].link)
        assert.is_true(r.items[2].currency)
        assert.equals(1500, r.resetAt)
    end)

    it("keeps the pick after the game empties the reward list", function()
        local r = RCPL_Vault_Snapshot(nil, acts, env())
        assert.is_true(RCPL_Vault_MarkPicked(r, "a"))
        acts[1].rewards, acts[1].saved = {}, acts[1].rewards
        local r2 = RCPL_Vault_Snapshot(r, acts, env(1100))
        acts[1].rewards = acts[1].saved
        assert.equals(2, #r2.items)
        assert.is_true(r2.items[1].picked)
        assert.is_nil(r2.items[2].picked)
    end)

    it("clears everything after the weekly reset", function()
        local r = RCPL_Vault_Snapshot(nil, acts, env())
        RCPL_Vault_MarkPicked(r, "a")
        local r2 = RCPL_Vault_Snapshot(r, { acts[2] }, env(1600))
        assert.equals(0, #r2.items)
        assert.equals(2100, r2.resetAt)
    end)

    it("ignores a pick for an unknown reward", function()
        assert.is_false(RCPL_Vault_MarkPicked(RCPL_Vault_Snapshot(nil, acts, env()), "zzz"))
    end)
end)
