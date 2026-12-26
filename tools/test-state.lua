package.path="root/usr/lib/lua/?.lua;"..package.path
local summarize=require("luci.model.telemt_state").summary
local function projection(kind)
    return {fields={
        {path="upstreams[0].type",value=kind},
        {path="upstreams[1].type",value="socks4"},
        {path="upstreams[1].enabled",value=false},
        {path="general.use_middle_proxy",value=false},
        {path="access.users.alice",value="private",redacted=true}
    }}
end
local c={status="published_match",pending_paths={}}
local d={desired=projection("direct"),effective=projection("direct"),runtime_sample_current=true,desired_status="valid",comparison=c}
local r={ok=true,data=d}
assert(summarize(r).status=="match")
d.effective=projection("socks5")
c.status="pending_publication"
c.pending_paths={"upstreams[0].type","access.users.alice"}
c.process_deferred_paths={"server.port"}
c.watcher_pending_paths={"access.users.alice"}
c.generation_pending_paths={"upstreams[0].type"}
local s=summarize(r)
assert(s.status=="different" and s.desired.route=="Direct" and s.effective.route=="SOCKS5")
assert(s.effective.count==1 and s.effective.middle==false)
assert(s.restart=="server.port" and s.hot=="access.users" and s.reload=="upstreams[0].type")
assert(not s.pending:find("alice"))
c.status="process_deferred"
assert(summarize(r).status=="different")
d.desired_status="invalid"
assert(summarize(r).status=="invalid")
d.runtime_sample_current=false
assert(summarize(r).status=="stale" and not summarize(r).effective)
d.runtime_sample_current=true
d.desired_status="valid"
d.comparison={status="published_match",pending_paths={},truncated=true}
assert(summarize(r).status=="unavailable")
assert(summarize(nil).status=="unavailable" and summarize({ok=false}).status=="unavailable")
print("Config state checks passed")
