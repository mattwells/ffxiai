-- From the repository root: lua tests/large_utf8.lua
-- No Windower, game client, or timing threshold required.
local native_concat = table.concat
local item_count = 8000
local largest_join = 0

-- Count fragments instead of copying each growing prefix as Windower does.
local function observed_concat(parts, ...)
    largest_join = math.max(largest_join, #parts)
    return native_concat(parts, ...)
end

local function load_codec(windower)
    local env = setmetatable({}, {__index = _G})
    if windower then
        env.table = setmetatable({concat = observed_concat}, {__index = table})
        env._raw = {table = {concat = native_concat}}
    end
    local chunk = assert(loadfile('jsonx.lua', 't', env))
    if setfenv then setfenv(chunk, env) end -- Lua 5.1
    return chunk()
end

-- MCP puts the serialized tool result inside a JSON string in the reply.
-- One non-ASCII item name is enough to exercise validation of the whole string.
local function reply(json)
    local items = json.array()
    for i = 1, item_count do
        items[i] = {id = i, name = 'Example item', count = 1}
    end
    items[4000].name = '♪Red Crab'
    local text = json.encode({items = items})
    local wire = json.encode({content = json.array({{type = 'text', text = text}})})
    local decoded = assert(json.decode(wire))
    assert(decoded.content[1].text == text)
    assert(json.decode(text).items[4000].name == '♪Red Crab')
    return wire
end

local plain = load_codec(false)
local windower = load_codec(true)
local expected = reply(plain)
assert(reply(windower) == expected)
assert(largest_join < item_count, 'Windower concat received ' .. largest_join .. ' fragments')

local replacement = '\239\191\189'
for _, json in ipairs({plain, windower}) do
    local valid = 'E♂ Mannequin / café / 雪 / 😀 / "\\' .. '\0'
    assert(json.decode(json.encode(valid)) == valid)
    local broken = 'a\255♪b\226\130'
    assert(json.decode(json.encode(broken)) == 'a' .. replacement .. '♪b' .. replacement:rep(2))
end

print('OK: large nested JSON, valid UTF-8 and malformed bytes')
