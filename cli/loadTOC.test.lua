dofile("setupTests.lua")

local loadTOC = dofile("cli/loadTOC.lua")

describe("loadTOC", function()
    after_each(function()
        _G.LOAD_TOC_TEST_ORDER = nil
    end)

    it("loads Lua files, XML scripts, and nested XML includes in manifest order", function()
        _G.LOAD_TOC_TEST_ORDER = {}

        loadTOC("cli/testData/loadTOC/addon.toc")

        assert.are_same({
            "Questie: first Lua",
            "inline XML script",
            "XML Lua file",
            "included XML Lua file",
            "last Lua",
        }, _G.LOAD_TOC_TEST_ORDER)
    end)

    it("loads the private loader and profiler first and publishes compatibility last on every client", function()
        local LoaderUsage = dofile("cli/loaderUsage.lua")
        for _, tocPath in ipairs(LoaderUsage.tocPaths) do
            local scripts = {}
            ---@param path string
            ---@param inlineSource? string
            loadTOC(tocPath, function(path, inlineSource)
                if inlineSource then
                    assert.is_nil(inlineSource:find("QuestieLoader", 1, true), path)
                end
                table.insert(scripts, path)
            end)

            assert.are_same("Modules/Libs/QuestieLoader.lua", scripts[1], tocPath)
            assert.are_same("Modules/Profiler/QuestieProfilerPreHook.lua", scripts[2], tocPath)
            assert.is_true(tContains(scripts, "Public/Legacy.lua"), tocPath)
            assert.are_same("Questie.lua", scripts[#scripts], tocPath)
        end
    end)

    it("treats leading whitespace before # as a file path, like the client does", function()
        -- The client only recognizes # as a comment in the first column, so this line names a file
        -- rather than a comment - one that does not exist, which the replay reports as a load error.
        local tocPath = "cli/testData/loadTOC/leadingWhitespaceComment.toc"
        local tocFile = assert(io.open(tocPath, "w"))
        tocFile:write("  # foo.lua\n")
        tocFile:close()

        local loaded, loadError = pcall(loadTOC, tocPath)
        os.remove(tocPath)

        assert.is_false(loaded)
        assert.matches("Error loading cli/testData/loadTOC/# foo.lua", loadError, 1, true)
    end)
end)
