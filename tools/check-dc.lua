local dc=dofile("root/usr/lib/lua/luci/model/telemt_dc.lua")
local n=require"nixio"
local server=assert(n.socket("inet","stream"))
assert(server:bind("127.0.0.1",0))
local ip,port=server:getsockname()
assert(server:listen(0))
local function check(dev,target,count,expected)
 local targets={}
 for i=1,count do targets[i]=target end
 local results=dc.run(dev,n,targets,port)
 print(dev or "system",count,table.concat(results,","))
 for i=1,count do assert(results[i]==expected) end
end
check("lo",ip,1,"connected")
check(nil,ip,5,"timeout")
server:close()
check(nil,ip,1,"refused")
check("absent0",ip,1,"error")
