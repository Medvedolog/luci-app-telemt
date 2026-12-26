-- Load the real WEB model with a minimal CBI stand-in. Any call to the
-- inherited parser can validate or remove the saved list, even on nil.
local function noop() end
package.loaded["luci.sys"] = { call = function() return 1 end }
package.loaded["luci.dispatcher"] = { build_url = function() return "/" end }
package.loaded["luci.model.uci"] = { cursor = function() return { foreach = noop, get = noop } end }
package.loaded["luci.model.telemt_web_link"] = {}

local submitted, saved, candidates
local calls = 0
local function parse(self, section, novld)
    assert(section == "web" and novld == false)
    calls = calls + 1
    return self:validate(candidates, section)
end
local function widget()
    return { section = widget, option = widget, taboption = widget,
        tab = noop, value = noop, depends = noop, parse = parse,
        enabled = "1", disabled = "0" }
end
Map = widget
dofile("root/usr/lib/lua/luci/model/cbi/telemt_web.lua")
function carrier_policy:formvalue(section) assert(section == "web"); return submitted end
function carrier_policy:cfgvalue(section) assert(section == "web"); return saved end
local function check(form, config, list, expectedCalls, valid)
    submitted, saved, candidates, calls = form, config, list, 0
    local result = carrier_candidates:parse("web", false)
    assert(calls == expectedCalls, "unexpected DynamicList parse count for " .. tostring(form))
    assert((result ~= nil) == valid)
    if valid then assert(result == list) end
end
local ordered = { "websocket", "https" }
check("fixed", "auto", nil, 0, false)
check("fixed", "auto", {"bad"}, 0, false)
check(nil, nil, nil, 0, false)
check(nil, "fixed", nil, 0, false)
check("auto", "fixed", ordered, 1, true)
check(nil, "auto", ordered, 1, true)
check("auto", "fixed", nil, 1, false)
check("auto", "auto", {}, 1, false)
check("auto", "auto", {"bad"}, 1, false)
check("auto", "auto", {"https", "https"}, 1, false)
print("WEB carrier policy checks passed")
