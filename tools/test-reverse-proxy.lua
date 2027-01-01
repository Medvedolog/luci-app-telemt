-- Load the real CBI model. Capture only staged UCI writes.
local saved = "haproxy"
local cursor = {foreach=function() end}
function cursor:get(_, _, key)
    if key=="tls_terminator" then return saved end
end
package.loaded["luci.sys"] = {call=function() return 1 end}
package.loaded["luci.dispatcher"] = {build_url=function() return "/action" end}
package.loaded["luci.model.uci"] = {cursor=function() return cursor end}
package.loaded["luci.model.telemt_web_link"] = {}
local fields, form, writes = {}, {}, {}
local function noop() end
local function widget(self, ...)
    local t = {tab=noop, value=noop, depends=noop, section=widget, option=widget,
        taboption=widget, enabled="1", disabled="0", map=self and (self.map or self)}
    local name=select(3,...)
    if name then
        fields[name]=t
        function t:formvalue() return form[name] end
    end
    return t
end
Map=function() return widget(nil) end
dofile("root/usr/lib/lua/luci/model/cbi/telemt_web.lua")
function m:set(section, k, v)
    assert(section=="general")
    writes[k]=v
    return true
end
function m:formvalue() return "27453" end
local preset=fields._mt_loopback_preset
form={tls_terminator="haproxy",haproxy_managed="1",haproxy_route="shared",enabled="1",_mt_loopback_port="44321"}
assert(preset:validate("1","web")=="1")
preset:write("web","0")
assert(not next(writes))
preset:write("web","1")
assert(writes.port=="44321" and writes.public_port=="443")
assert(writes.listen_ipv4_addr=="127.0.0.1" and writes.listen_ipv6=="0" and writes.auto_fw=="0")
assert(writes.proxy_protocol_ipv4=="1" and writes.proxy_protocol_trusted_cidrs[1]=="127.0.0.1/32")
for _,bad in ipairs({"443","27453","9091","9092","65536","", "001"}) do
    form._mt_loopback_port=bad
    assert(not preset:validate("1","web"))
end
form._mt_loopback_port="44321"
form.haproxy_route="fake"
assert(not preset:validate("1","web"))
form.enabled=nil
assert(preset:validate("1","web"))
form.tls_terminator="external"
assert(not preset:validate("1","web"))
for _,kind in ipairs({"haproxy","nginx","external"}) do
    saved=kind
    dofile("root/usr/lib/lua/luci/model/cbi/telemt_web.lua")
    local html=fsa.cfgvalue()
    assert((html:find("takeover', true",1,true)~=nil)==(kind=="haproxy"))
    assert((html:find("Preview",1,true)~=nil)==(kind=="haproxy"))
end
print("Reverse proxy preset and action visibility passed")
