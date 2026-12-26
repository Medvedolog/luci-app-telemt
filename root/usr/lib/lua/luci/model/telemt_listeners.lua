-- Presentation only. Core remains authoritative for listener validation.
local M = {}
local function enabled(v)
    return v == "1" or v == "true" or v == "yes" or v == "on" or v == "enabled"
end

function M.wan(cfg, found, running)
    local auto = enabled(cfg("auto_fw","0"))
    local v4, v6 = enabled(cfg("listen_ipv4","1")), enabled(cfg("listen_ipv6","0"))
    local a6 = cfg("listen_ipv6_addr","::")
    local loopback = (v4 or v6)
        and (not v4 or cfg("listen_ipv4_addr","0.0.0.0"):match("^127%."))
        and (not v6 or a6:match("^[0:]+:0*1$") or a6:match("^[0:]+:0%.0%.0%.1$"))
    if found then
        return "WAN auto-rule present", (not auto or loopback or not running)
            and "(Differs from configuration)" or "(Other rules may apply)"
    end
    if not auto then return "WAN auto-rule absent", "(Disabled)" end
    if not running then return "WAN auto-rule absent", "(Service stopped)" end
    if loopback then
        return "Enabled but suppressed (Loopback only)", "(WAN auto-rule absent)"
    end
    return "WAN auto-rule absent", "(Differs from configuration)"
end

-- Do not expose arbitrary command output, user input or HTML to CBI.
local errors = {
    ["Enable at least one IP family"] = "Enable at least one IPv4 or IPv6 listener.",
    ["Invalid PROXY timeout"] = "PROXY header timeout must be 1 to 60000 ms.",
    ["Invalid trusted IP/CIDR"] = "Trusted reverse proxies: enter a valid IP address or CIDR.",
    ["Invalid or unrestricted trusted range"] = "Trusted reverse proxies: use /1 to /32 for IPv4 or /1 to /128 for IPv6. /0 is not allowed.",
    ["CIDR contains host bits"] = "Trusted reverse proxies: use the network address for a subnet, or a single IP without a prefix.",
    ["Missing trusted proxy for listener family"] = "Add a trusted proxy for each IP family with incoming PROXY Protocol enabled.",
    ["NO_VALIDATOR"] = "Listener validator unavailable. Install Telemt Core 3.5.17-r1 and ucode.",
    ["NO_ADDRESSES"] = "Cannot read local addresses. Check ip addr show on the router."
}
local addresses = {
    ["Invalid listener address"] = "enter a valid IP address of this family without a port or prefix.",
    ["Listener address not assigned locally"] = "this address is not assigned to the router. Check the interface and its address.",
    ["Mapped or link-local listener requires a different bind address"] = "choose a different address. Mapped and link-local IPv6 cannot be used."
}
local function run(exec, args)
    local quoted = {}
    for i,v in ipairs(args) do quoted[i] = "'" .. v .. "'" end
    local cmd = [=[command -v ucode >/dev/null && test -r /usr/libexec/telemt-listeners.uc || { echo NO_VALIDATOR; exit 1; }
local_ips=$(ip addr show 2>/dev/null) || { echo NO_ADDRESSES; exit 1; }
assigned=$(printf '%s\n' "$local_ips" | awk '($1=="inet" || $1=="inet6") && !/tentative|dadfailed/ {split($2,a,"/"); print a[1]}')
ucode /usr/libexec/telemt-listeners.uc ]=] .. table.concat(quoted," ") .. ' "$assigned" 2>&1'
    return (exec(cmd) or ""):match("^%s*(.-)%s*$")
end

function M.validate(exec, args)
    local fields = {"IPv4 listener","IPv4 Listen Address","IPv4 PROXY Protocol",
        "IPv6 listener","IPv6 Listen Address","IPv6 PROXY Protocol","Trusted reverse proxies","PROXY header timeout"}
    for i,label in ipairs(fields) do
        local v = args[i]
        if type(v) ~= "string" or v:find("[^0-9A-Fa-f:./ ]") then
            return nil, label .. ": invalid characters."
        end
    end
    if (args[1]=="1" and args[3]=="1" or args[4]=="1" and args[6]=="1") and not args[7]:match("%S") then
        return nil, "Trusted reverse proxies: add at least one trusted IP or CIDR before enabling PROXY Protocol."
    end
    local reason = run(exec,args)
    if reason:match("^[01] %[%s*.-%]$") then return true end
    if addresses[reason] then
        local family = args[1] == "1" and "IPv4" or "IPv6"
        -- Core checks IPv4 first. Isolate it only on a dual-stack address error.
        if args[1]=="1" and args[4]=="1" then
            local first = run(exec,{"1",args[2],"0","0","::","0","","1000"})
            if first:match("^[01] %[") then family = "IPv6" end
        end
        return nil, family .. " Listen Address: " .. addresses[reason]
    end
    return nil, errors[reason] or "Listener validation failed. Check the Telemt Core installation and system log."
end
return M
