-- Fixed IPv4 targets only. No DNS, payload, route or firewall changes.
local M = {}
local dcs = {"149.154.175.50","149.154.167.51","149.154.175.100","149.154.167.91","149.154.171.5"}

function M.wans(cursor)
    local zones, devices = {}, {}
    pcall(cursor.foreach, cursor, "firewall", "zone", function(z)
        if z.name == "wan" or z.masq == "1" then
            local names = type(z.network) == "table" and table.concat(z.network," ") or z.network or ""
            for name in names:gmatch("%S+") do zones[name] = true end
        end
    end)
    local data = require("luci.jsonc").parse(require("luci.sys").exec(
        "ubus -t 1 call network.interface dump 2>/dev/null") or "")
    assert(data and data.interface, "network.interface dump unavailable")
    for _,i in ipairs(data.interface) do
        local name, dev, wan = i.interface, i.l3_device, zones[i.interface]
        for _,r in ipairs(i.route or {}) do
            if r.target == "0.0.0.0" and tonumber(r.mask) == 0 then wan = true end
        end
        if wan and i.up and dev and dev ~= "lo" and #dev <= 15 and dev:match("^[%w_.%-]+$")
            and name and name:match("^[%w_.%-]+$") then devices[name] = dev end
    end
    return devices
end

-- Linux errno values on the three supported package architectures.
local function status(code)
    if code == 0 then return "connected" end
    if code == 111 then return "refused" end
    if code == 110 then return "timeout" end
    return "error"
end

function M.run(device, nx, targets, port)
    nx, targets, port = nx or require("nixio"), targets or dcs, port or 443
    local result, waiting, opened = {}, {}, {}
    local function now()
        local s, us = nx.gettimeofday()
        return s * 1000 + math.floor(us / 1000)
    end
    local function probe()
        local deadline = now() + 3000
        for i,ip in ipairs(targets) do
            result[i] = "error"
            local sock = nx.socket("inet","stream")
            opened[i] = sock
            if sock and sock:setblocking(false) and
                (not device or sock:setopt("socket","bindtodevice",device)) then
                local ok, code = sock:connect(ip,port)
                if ok then result[i] = "connected"
                elseif code == nx.const.EINPROGRESS then
                    waiting[#waiting+1] = {fd=sock,events=nx.poll_flags("out"),id=i}
                else result[i] = status(code) end
            end
        end
        -- Each successful poll removes at least one fd. All share one deadline.
        local budget = 3000
        while #waiting > 0 do
            budget = math.min(budget, deadline - now())
            if budget <= 0 then
                for _,w in ipairs(waiting) do result[w.id] = "timeout" end
                break
            end
            local ready = nx.poll(waiting,budget)
            if ready == nil then break end
            if not ready or ready == 0 then
                for _,w in ipairs(waiting) do result[w.id] = "timeout" end
                break
            end
            local before = #waiting
            for i=before,1,-1 do
                local w = waiting[i]
                if w.revents and w.revents ~= 0 then
                    result[w.id] = status(w.fd:getopt("socket","error"))
                    table.remove(waiting,i)
                end
            end
            if before == #waiting then break end
        end
    end
    local ok = pcall(probe)
    for _,s in pairs(opened) do if s then pcall(s.close,s) end end
    if not ok then for i=1,#targets do result[i] = "error" end end
    return result
end
return M
