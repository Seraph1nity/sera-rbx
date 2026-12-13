
local BODY_PATH = os.getenv("PR_BODY_FILE") or "/tmp/pr-body.md"
local FILES_PATH = os.getenv("PR_FILES_FILE") or "/tmp/pr-files.txt"

local errors = {}

local function fail(message)
    errors[#errors + 1] = message
end

local function read(path)
    local file = io.open(path, "r")
    if not file then
        error("Cannot read " .. path)
    end

    local data = file:read("*a")
    file:close()
    return data
end

local body = read(BODY_PATH)
local changed_files = {}

-- Only newly added files are supplied by the workflow.
for line in read(FILES_PATH):gmatch("[^\r\n]+") do
    if line ~= "" then
        changed_files[#changed_files + 1] = line
    end
end

local function kebab(value)
    return value:match("^[a-z0-9]+%-?[a-z0-9%-]*[a-z0-9]$")
        or value:match("^[a-z0-9]+$")
end

local function valid_model(path)
    local directory, filename = path:match(
        "^rbxls/([^/]+)/([^/]+)$"
    )

    if not directory or not filename then
        return false, "Invalid location: " .. path
    end

    if not kebab(directory) then
        return false, "Directory must be kebab-case: " .. directory
    end

    local stem, extension = filename:match(
        "^(.+)%.([^.]+)$"
    )

    if not stem or (extension ~= "rbxl" and extension ~= "rbxlx") then
        return false, "Only .rbxl and .rbxlx are accepted: " .. filename
    end

    if not kebab(stem) then
        return false, "Filename must be kebab-case: " .. filename
    end

    return true
end

-- Verify confirmations.
local confirmations = {
    "I confirm these files are my submissions",
    "I confirm the files aren't NSFW",
    "I confirm that these files don't contain"
}

for _, confirmation in ipairs(confirmations) do
    local found = false

    for line in body:gmatch("[^\r\n]+") do
        if line:match("^%s*%- %[xX%]") and line:find(confirmation, 1, true) then
            found = true
            break
        end
    end

    if not found then
        fail("Missing confirmation: " .. confirmation)
    end
end

-- Extract listed filenames.
local listed = {}

local files_section = body:match(
    "## Files being submitted(.-)### Required confirmations"
)

if not files_section then
    fail("Missing Files being submitted section")
else
    for line in files_section:gmatch("[^\r\n]+") do
        local filename = line:match("^%s*%-%s+([^%s]+)%s*$")

        if filename then
            if listed[filename] then
                fail("Duplicate listed filename: " .. filename)
            end

            listed[filename] = true
        end
    end
end

-- Extract metadata blocks.
local metadata = {}

local info_section = body:match(
    "```toml(.-)```"
)

if not info_section then
    fail("Missing TOML metadata codeblock")
else
    local current = nil

    local function save_current()
        if not current then return end

        if not current.File then
            fail("Metadata entry missing File")
        else
            if metadata[current.File] then
                fail("Duplicate metadata: " .. current.File)
            end

            metadata[current.File] = current

            if not current.Name or current.Name == "" then
                fail("Missing Name for " .. current.File)
            end

            if not current.Description or current.Description == "" then
                fail("Missing Description for " .. current.File)
            end
        end
    end

    for line in info_section:gmatch("[^\r\n]+") do
        if line:match("^%s*%[%[Files%]%]") then
            save_current()
            current = {}
        elseif current then
            local key, value = line:match(
                '^%s*([%w_]+)%s*=%s*"([^"]*)"%s*$'
            )

            if key then
                current[key] = value
            end
        end
    end

    save_current()
end

-- Validate changed files.
local uploaded = {}

for _, path in ipairs(changed_files) do
    local ok, reason = valid_model(path)

    if not ok then
        fail(reason)
    else
        local filename = path:match("([^/]+)$")

        if uploaded[filename] then
            fail("Duplicate uploaded filename: " .. filename)
        end

        uploaded[filename] = true

        if not listed[filename] then
            fail("Uploaded file missing from form: " .. filename)
        end

        if not metadata[filename] then
            fail("Missing metadata for uploaded file: " .. filename)
        end
    end
end

-- Validate form entries against actual uploads.
for filename in pairs(listed) do
    if not uploaded[filename] then
        fail("Listed file was not uploaded: " .. filename)
    end
end

for filename in pairs(metadata) do
    if not uploaded[filename] then
        fail("Metadata references an unuploaded file: " .. filename)
    end
end

if #changed_files == 0 then
    fail("No newly added model files found")
end

if #errors > 0 then
    print("SUBMISSION INVALID:")

    for _, message in ipairs(errors) do
        print("- " .. message)
    end

    os.exit(1)
end

print("SUBMISSION VALID")
print("Validated " .. #changed_files .. " model files.")
