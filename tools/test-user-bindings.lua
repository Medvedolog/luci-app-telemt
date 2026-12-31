-- Exercise the actual CBI creation and deletion functions with staged UCI.
local root = "root/usr/lib/lua/luci/model/cbi/"
local f = assert(io.open(root .. "telemt_legacy.lua"))
local source = f:read("*a")
f:close()
local rows = {
    alice={[".type"]="user"}, bob={[".type"]="user"},
    a={[".type"]="web_profile", user="alice"},
    b={[".type"]="web_profile", user="alice", enabled="0"},
    c={[".type"]="web_profile", user="bob"},
    d={[".type"]="web_profile", user="unknown"}
}
local uci = {}
function uci:foreach(config, kind, callback)
    assert(config == "telemt")
    for id, row in pairs(rows) do
        row[".name"] = id
        if row[".type"] == kind then callback(row) end
    end
end
function uci:get_all(_, id) return rows[id] end
function uci:get(_, id) return rows[id] and rows[id][".type"] end
function uci:delete(_, id) rows[id] = nil; return true end
sys = {call=function() return 0 end}
package.loaded["luci.sys"] = sys
package.loaded["luci.dispatcher"] = {build_url=function() return "/web_qr" end}
package.loaded["luci.model.uci"] = {cursor=function() return uci end}
package.loaded["luci.model.telemt_web_link"] = {}
local m = {uci=uci}
function m:set(section, key, value) rows[section][key] = value; return true end
function m:del(section) return uci:delete("telemt", section) end
s2 = {sectiontype="user", map=m}
m.children = {s2}
TypedSection = {
    create=function(_, id) rows[id]={[".type"]="user"}; return true end,
    remove=function(self, id) return self.map:del(id) end
}
local chunk = assert(source:match("(s2%.create = function.-)local sec = s2:option"))
assert((loadstring or load)(chunk))()
dofile(root .. "telemt_users_web.lua").attach(m)
assert(s2:create("newuser"))
local secret = rows.newuser.secret
assert(#secret == 32 and secret:match("^%x+$"))
assert(not s2:create("newuser") and rows.newuser.secret == secret)
assert(not s2:create("bad name"))
rows.newbinding = {[".type"]="web_profile", user="newuser"}
assert(s2:remove("alice"))
assert(not rows.a and not rows.b and not rows.alice)
assert(rows.c and rows.d)
m:del("bob")
m:on_before_save()
assert(not rows.c and rows.d and rows.newbinding and rows.newuser.secret == secret)
print("Shared user creation and WEB binding deletion passed")
