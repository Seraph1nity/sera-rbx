
local ROOT = "rbxls"
local OUTPUT = "source/__data/list.json"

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

local function parse_value(value)
    value = trim(value)

    -- Support standard TOML strings and the backtick
    -- format from the original example.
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
    os.execute("mkdir -p source")

    -- Find all RBXL files recursively.
    local pipe = io.popen(
        "find " .. shell_quote(ROOT)
        .. " -type f -iname '*.rbxl' -print"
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

    local entries = {}

    for _, rbxl_path in ipairs(files) do
        local directory = rbxl_path:match("^(.*)/[^/]+$")
        local filename = rbxl_path:match("([^/]+)$")

        local toml_path = directory .. "/data.toml"
        local metadata = parse_toml(toml_path)

        if metadata then
            local entry = {
                Name = filename,
                Description = metadata.Description or "",
                Author = get_git_author(rbxl_path),
                File = rbxl_path
            }

            entries[#entries + 1] = entry

            print("Added: " .. filename)
        else
            print("Skipped (missing data.toml): " .. directory)
        end
    end

    local output = {}

    for _, entry in ipairs(entries) do
        output[#output + 1] = encode_entry(entry)
    end

    local file = assert(io.open(OUTPUT, "w"))

    file:write("[\n")
    file:write(table.concat(output, ",\n"))
    file:write("\n]\n")

    file:close()

    print(string.format(
        "Generated %s with %d entries.",
        OUTPUT,
        #entries
    ))
end

generate()
