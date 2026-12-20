package.path = "root/usr/lib/lua/?.lua;" .. package.path
local m = require "luci.model.telemt_listeners"
local cfg = {auto_fw="1",listen_ipv4_addr="127.0.0.1"}
local function get(k,default) return cfg[k] or default end
local count=0
local function status(expected,found,running)
    local s,t=m.wan(get,found,running ~= false)
    assert((s.." "..t):find(expected,1,true),s.." "..t)
    count=count+1
end
local suppressed="Enabled but suppressed (Loopback only)"
status(suppressed)
status("Differs from configuration",true)
status("Service stopped",false,false)
cfg.auto_fw="0"
status("Disabled")
cfg.auto_fw="1"
cfg.listen_ipv4_addr="127.12.34.56"
cfg.listen_ipv6="1"
cfg.listen_ipv6_addr="::1"
status(suppressed)
cfg.listen_ipv4="0"
cfg.listen_ipv6_addr="0:0:0:0:0:0:0:1"
status(suppressed)
cfg.listen_ipv6_addr="::"
cfg.listen_ipv4="1"
status("Differs from configuration")
status("Other rules may apply",true)
cfg.listen_ipv6="0"
cfg.listen_ipv4_addr="0.0.0.0"
status("WAN auto-rule present",true)
cfg.listen_ipv4="0"
status("Differs from configuration")

local function check(exec,expected,args)
    local ok,msg = m.validate(exec,args)
    if expected then assert(not ok and msg:find(expected,1,true),msg or "unexpected success")
    else assert(ok,msg) end
    count=count+1
end
local a={"1","127.0.0.1","0","0","::","0","","1000"}
check(function() return "1 [ ]\n" end,nil,a)
check(function() return "Listener address not assigned locally\n" end,"not assigned",a)
check(function() return "NO_VALIDATOR" end,"Install Telemt Core",a)
check(function() return "NO_ADDRESSES" end,"Cannot read",a)
check(function() return "<html>unknown</html>" end,"validation failed",a)
a[2]="<bad>"
check(function() error("must not run") end,"IPv4 Listen Address",a)
a[2]="127.0.0.1"
a[3]="1"
check(function() error("must not run") end,"at least one trusted",a)

-- Optional integration pass using the unchanged Core validator and a fixed
-- interface snapshot. The regular CI job only requires Lua.
local path=os.getenv("TELEMT_VALIDATOR")
if path then
    assert(path:match("^[/._%w%-]+$"))
    local function exec(cmd)
        cmd=cmd:gsub("/usr/libexec/telemt%-listeners.uc",path)
        local pipe=assert(io.popen("ip() { printf 'inet 192.0.2.1/24\\ninet6 ::1/128\\ninet6 fe80::1/64\\n'; }\n"..cmd))
        local result=pipe:read("*a")
        pipe:close()
        return result
    end
    local function test(expected,...) check(exec,expected,{...}) end
    test(nil,"1","0.0.0.0","0","0","::","0","","1000")
    test(nil,"1","192.0.2.1","1","1","::1","1","127.0.0.1/32 ::1/128","1000")
    test("at least one IPv4","0","0.0.0.0","0","0","::","0","","1000")
    test("IPv4 Listen Address","1","999.0.0.1","0","1","::","0","","1000")
    test("IPv6 Listen Address","1","127.0.0.1","0","1","bad::bad::","0","","1000")
    test("not assigned","1","192.0.2.2","0","0","::","0","","1000")
    test("link-local","0","0.0.0.0","0","1","fe80::1","0","","1000")
    test("timeout","1","127.0.0.1","1","0","::","0","127.0.0.1","0")
    test("valid IP address or CIDR","1","127.0.0.1","1","0","::","0","999.0.0.1","1000")
    test("/0 is not allowed","1","127.0.0.1","1","0","::","0","0.0.0.0/0","1000")
    test("network address","1","127.0.0.1","1","0","::","0","192.0.2.1/24","1000")
    test("each IP family","1","127.0.0.1","1","1","::1","1","127.0.0.1","1000")
end
print("Listener UI checks passed: "..count)
