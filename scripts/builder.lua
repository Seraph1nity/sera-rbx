
local ROOT = "rbxls"
local OUTPUT = "src/__data/list.json"

local function trim(s)
    return s:match("^%s*(.-)%s*$")
end

local function shell_quote(s)
    return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function read_file(path)
    local file = io.open(path, "r")
    if not file then return nil end

    local content = file:read("*a")
    file:close()
    return content
end

local function file_exists(path)
    local file = io.open(path, "rb")
    if not file then return false end
    file:close()
    return true
end

local function write_file(path, content)
    local file = assert(io.open(path, "w"))
    file:write(content)
    file:close()
end

local function parse_value(value)
    value = trim(value)

    local quote = value:sub(1, 1)

    if quote == '"' and value:sub(-1) == '"' then
        value = value:sub(2, -2)
        value = value:gsub("\\n", "\n")
        value = value:gsub('\\"', '"')
        value = value:gsub("\\\\", "\\")
    elseif quote == "`" and value:sub(-1) == "`" then
        value = value:sub(2, -2)
    end

    return value
end

local function parse_toml(path)
    local content = read_file(path)
    if not content then return nil end

    local info = {}

    for line in content:gmatch("[^\r\n]+") do
        local key, value = line:match(
            "^%s*([%w_]+)%s*=%s*(.-)%s*$"
        )

        if key then
            info[key] = parse_value(value)
        end
    end

    return info
end

local function get_git_author(path)
    local command = "git log -1 --format=%an -- "
        .. shell_quote(path)

    local pipe = io.popen(command)
    if not pipe then return "Unknown" end

    local author = trim(pipe:read("*a") or "")
    pipe:close()

    if author == "" then
        return "Unknown"
    end

    return author
end

local function toml_escape(value)
    return tostring(value)
        :gsub("\\", "\\\\")
        :gsub('"', '\\"')
        :gsub("\n", "\\n")
        :gsub("\r", "\\r")
end

local function generate_toml(path, name, author)
    local content = string.format(
        [=[
[[Info]]
Name = "%s"
Description = "%s"
Author = "%s"
]=],
        toml_escape(name .. ".rbxl"),
        toml_escape(name .. " Source RBXL"),
        toml_escape(author)
    )

    write_file(path, content)

    print("Generated metadata: " .. path)
end

local function json_escape(value)
    local replacements = {
        ['"'] = '\\"',
        ['\\'] = '\\\\',
        ['\b'] = '\\b',
        ['\f'] = '\\f',
        ['\n'] = '\\n',
        ['\r'] = '\\r',
        ['\t'] = '\\t'
    }

    return '"' .. tostring(value):gsub(
        '[%z\1-\31\\"]',
        function(c)
            return replacements[c] or string.format(
                "\\u%04x", c:byte()
            )
        end
    ) .. '"'
end

local function encode_entry(entry)
    return string.format(
        [[
    {
      "Name": %s,
      "Description": %s,
      "Author": %s,
      "File": %s
    }]],
        json_escape(entry.Name),
        json_escape(entry.Description),
        json_escape(entry.Author),
        json_escape(entry.File)
    )
end

local function generate()
    os.execute("mkdir -p src/__data")

    local pipe = io.popen(
        "find " .. shell_quote(ROOT)
        .. " -type f \\( -iname '*.rbxl' -o -iname '*.rbxm' \\) -print"
    )

    if not pipe then
        error("Failed to scan " .. ROOT)
    end

    local files = {}

    for path in pipe:lines() do
        files[#files + 1] = path
    end

    pipe:close()

    table.sort(files)

    -- Always create a fresh list.
    -- Old entries are never retained.
    local entries = {}

    for _, file_path in ipairs(files) do
        -- Ignore files that disappeared during scanning.
        if not file_exists(file_path) then
            print("Skipped (file no longer exists): " .. file_path)
        else
            local directory = file_path:match("^(.*)/[^/]+$")
            local filename = file_path:match("([^/]+)$")
            local name = filename:gsub("%.[^.]+$", "")

            -- Handle files inside a folder named ".rbxl".
            if directory:match("/?([^/]+)$") == ".rbxl" then
                name = directory:match("([^/]+)/%.rbxl$")
                    or name
            end

            local toml_path = directory .. "/" .. name .. ".toml"

            local metadata = parse_toml(toml_path)

            -- Support the legacy shared metadata file.
            if not metadata then
                metadata = parse_toml(directory .. "/data.toml")
            end

            local author = get_git_author(file_path)

            -- Generate metadata if neither file exists.
            if not metadata then
                generate_toml(toml_path, name, author)
                metadata = parse_toml(toml_path)
            end

            -- Check again before adding the entry.
            if file_exists(file_path) then
                entries[#entries + 1] = {
                    Name = metadata.Name or filename,
                    Description = metadata.Description or "",
                    Author = metadata.Author or author,
                    File = file_path
                }

                print("Added: " .. filename)
            else
                print("Skipped (file disappeared): " .. file_path)
            end
        end
    end

    local output = {}

    for _, entry in ipairs(entries) do
        output[#output + 1] = encode_entry(entry)
    end

    -- Overwrite list.json with only currently existing files.
    write_file(
        OUTPUT,
        "[\n" .. table.concat(output, ",\n") .. "\n]\n"
    )

    print(string.format(
        "Generated %s with %d entries.",
        OUTPUT,
        #entries
    ))
end

generate()
