dofile("setupTests.lua")

local lfs = require("lfs")

describe("VersionCheckDB", function()
    -- GetRequiredContract reads X-QuestieDB-Contract from whichever flavor TOC the client loaded, so every
    -- flavor must require the same contract. build.test.py checks this in CI; this checks it while developing.
    it("finds the same QuestieDB contract in every flavor TOC", function()
        local contracts = {}
        for file in lfs.dir(".") do
            if file:match("^Questie_.+%.toc$") then
                local handle = assert(io.open(file, "r"))
                local toc = "\n" .. handle:read("*a")
                handle:close()
                contracts[file] = toc:match("\n##%s*X%-QuestieDB%-Contract:%s*(%d+)") or "missing"
            end
        end

        local required = contracts["Questie_Vanilla.toc"]
        assert.is_truthy(tonumber(required), "Questie_Vanilla.toc requires no X-QuestieDB-Contract")
        local expected = {}
        for file in pairs(contracts) do
            expected[file] = required
        end
        assert.are_same(expected, contracts)
    end)
end)
