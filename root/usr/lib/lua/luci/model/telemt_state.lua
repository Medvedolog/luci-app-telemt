-- Keep the projections on the router. Send only route labels and safe field names.
local M = {}
local labels = {direct="Direct", socks4="SOCKS4", socks5="SOCKS5", shadowsocks="Shadowsocks"}
local function snapshot(p)
    if type(p) ~= "table" or p.truncated or type(p.fields) ~= "table" then return nil end
    local routes, off, mp = {}, {}, nil
    for _, f in ipairs(p.fields) do
        if type(f) == "table" and type(f.path) == "string" and not f.redacted then
            local index, key = f.path:match("^upstreams%[(%d+)%]%.(%w+)$")
            if index and key == "type" then routes[index] = labels[f.value] or "Unknown" end
            if index and key == "enabled" then off[index] = f.value == false end
            if f.path == "general.use_middle_proxy" and type(f.value) == "boolean" then mp = f.value end
        end
    end
    local name, count = nil, 0
    for i, t in pairs(routes) do
        if not off[i] then
            count = count + 1
            name = name and name ~= t and "Mixed" or t
        end
    end
    return {route=name, count=count, middle=mp}
end

local function changes(paths)
    if type(paths) ~= "table" then return nil end
    local seen, names = {}, {}
    for _, path in ipairs(paths) do
        if type(path) == "string" then
            -- Never expose map keys, usernames or unvalidated arbitrary paths.
            local name = path:match("^upstreams%[%d+%]%.[%w_]+$") or path:match("^[%a_]+%.[%w_]+") or path:match("^upstreams") or "other"
            if not seen[name] and #names == 10 then names[11] = "…"; break end
            if not seen[name] then
                names[#names+1] = name
                seen[name] = true
            end
        end
    end
    return table.concat(names, ", ")
end

function M.summary(reply)
    local d = type(reply) == "table" and reply.ok == true and reply.data
    if type(d) ~= "table" then return {status="unavailable"} end
    if d.runtime_sample_current ~= true then return {status="stale"} end
    local v = {effective=snapshot(d.effective), desired=snapshot(d.desired), status="unavailable"}
    if d.desired_status == "invalid" then v.status="invalid"; return v end
    local c = d.comparison
    if d.desired_status ~= "valid" or type(c) ~= "table" then return v end
    v.hot = changes(c.watcher_pending_paths)
    v.reload = changes(c.generation_pending_paths)
    v.restart = changes(c.process_deferred_paths)
    v.pending = changes(c.pending_paths)
    v.truncated = c.truncated == true
    if c.status == "published_match" and v.pending == "" and not v.truncated and v.desired and v.effective then
        v.status = "match"
    elseif c.status == "pending_publication" or c.status == "process_deferred" then
        v.status = "different"
    end
    return v
end
return M
