-- Walk the same load-time Script and Include elements for execution and validation, in document order.
-- Frame declarations and their event handlers are outside this load graph.

local function NormalizePath(path)
    path = string.gsub(path, "\\", "/")

    local segments = {}
    for segment in string.gmatch(path, "[^/]+") do
        if segment == ".." then
            table.remove(segments)
        elseif segment ~= "." then
            table.insert(segments, segment)
        end
    end
    return table.concat(segments, "/")
end

local function DirectoryOf(path)
    return string.match(path, "^(.*)/[^/]*$") or ""
end

local function ResolvePath(directory, referencedPath)
    if directory == "" then
        return NormalizePath(referencedPath)
    end
    return NormalizePath(directory .. "/" .. referencedPath)
end

local function ReadFile(path)
    local file, openError = io.open(path, "r")
    if not file then
        error("Error loading " .. path .. ": " .. tostring(openError), 0)
    end

    local contents = file:read("*a")
    file:close()
    return contents
end

---@param chunk function
---@param path string
---@param ... any
local function RunChunk(chunk, path, ...)
    local succeeded, runError = pcall(chunk, ...)
    if not succeeded then
        error("Error loading " .. path .. ": " .. tostring(runError), 0)
    end
end

---@alias VisitScript fun(path: string, inlineSource?: string)

---@param path string
---@param visit VisitScript
local function VisitPath(path, visit)
    path = NormalizePath(path)
    if not string.match(string.lower(path), "%.xml$") then
        visit(path)
        return
    end

    -- XML comments may contain disabled Script or Include elements. Remove them before walking the
    -- executable elements in document order, just as the client ignores them.
    local xml = string.gsub(ReadFile(path), "<!%-%-.-%-%->", "")
    local xmlDirectory = DirectoryOf(path)
    local cursor = 1

    while true do
        local elementStart, elementEnd, elementName, attributes =
            string.find(xml, "<([%a]+)([^>]*)>", cursor)
        if not elementStart then
            return
        end
        cursor = elementEnd + 1

        if elementName == "Include" then
            local includedFile = string.match(attributes, 'file%s*=%s*"([^"]+)"')
            if includedFile then
                VisitPath(ResolvePath(xmlDirectory, includedFile), visit)
            end
        elseif elementName == "Script" then
            local scriptFile = string.match(attributes, 'file%s*=%s*"([^"]+)"')
            if scriptFile then
                VisitPath(ResolvePath(xmlDirectory, scriptFile), visit)
            elseif not string.match(attributes, "/%s*$") then
                local closeStart, closeEnd = string.find(xml, "</Script%s*>", cursor)
                if not closeStart then
                    error("Error loading " .. path .. ": unclosed inline Script element", 0)
                end

                local scriptSource = string.sub(xml, cursor, closeStart - 1)
                if string.find(scriptSource, "%S") then
                    visit(path .. ":<Script>", scriptSource)
                end
                cursor = closeEnd + 1
            end
        end
    end
end

---Run one manifest with a fresh addon namespace, or visit its scripts without executing them.
---@param path string
---@param visit? VisitScript Called synchronously for each file and inline script, including nested XML.
local function loadTOC(path, visit)
    local addon = {}

    ---@param scriptPath string
    ---@param inlineSource? string
    local function ExecuteScript(scriptPath, inlineSource)
        local chunk, compileError
        if inlineSource then
            chunk, compileError = loadstring(inlineSource, "@" .. scriptPath)
        else
            chunk, compileError = loadfile(scriptPath)
        end
        if not chunk then
            error("Error loading " .. scriptPath .. ": " .. tostring(compileError), 0)
        end

        -- Keep inline scripts independent of addon arguments. Only file loads rely on them.
        if inlineSource then
            RunChunk(chunk, scriptPath)
        else
            RunChunk(chunk, scriptPath, "Questie", addon)
        end
    end

    path = NormalizePath(path)
    local tocDirectory = DirectoryOf(path)
    local tocFile, openError = io.open(path, "r")
    if not tocFile then
        error("Error loading " .. path .. ": " .. tostring(openError), 0)
    end

    for line in tocFile:lines() do
        -- The client treats # as a comment marker only in the first column; whitespace before #
        -- starts a filename, so the comment check must see the raw line, not the trimmed entry.
        local entry = string.match(line, "^%s*(.-)%s*$")
        if entry ~= "" and not string.match(line, "^#") then
            VisitPath(ResolvePath(tocDirectory, entry), visit or ExecuteScript)
        end
    end
    tocFile:close()
end

return loadTOC
