-- ==============================================================================
-- Telemt LuCI Controller
-- Registers the application inside OpenWrt's main navigation tree.
-- ==============================================================================
module("luci.controller.telemt", package.seeall)

function index()
    -- Main legacy CBI page.
    entry({"admin", "services", "telemt"}, cbi("telemt"), _("Telemt MTProxy"), 50).dependent = true

    -- Telemt 3.5.6+ WEB Proxy configuration. Kept in a separate CBI model so the
    -- large legacy telemt.lua does not become the second source of WEB logic.
    entry({"admin", "services", "telemt", "web"}, cbi("telemt_web")).leaf = true

    -- AJAX-only frontend helper endpoint. It never accepts arbitrary commands:
    -- only the three fixed operations supported by the core helpers are allowed.
    entry({"admin", "services", "telemt", "web_frontend_action"}, call("web_frontend_action")).leaf = true

    -- Read-only QR endpoint. The browser supplies only a UCI profile section id;
    -- the tg://webproxy link itself is assembled server-side from shared UCI data.
    entry({"admin", "services", "telemt", "web_qr"}, call("web_qr")).leaf = true
    entry({"admin", "services", "telemt", "web_lifecycle"}, call("web_lifecycle")).leaf = true
end

function web_frontend_action()
    local http = require "luci.http"
    local sys = require "luci.sys"
    local uci = require("luci.model.uci").cursor()

    if http.getenv("REQUEST_METHOD") ~= "POST" then
        http.status(405, "Method Not Allowed")
        http.prepare_content("text/plain")
        http.write("POST required\n")
        return
    end

    -- Old supported LuCI versions do not consistently provide http.formtoken().
    -- Requiring an XHR-only header prevents ordinary cross-origin HTML forms from
    -- invoking a destructive helper while preserving compatibility with 21.02+.
    if http.getenv("HTTP_X_REQUESTED_WITH") ~= "XMLHttpRequest" then
        http.status(403, "Forbidden")
        http.prepare_content("text/plain")
        http.write("XHR required\n")
        return
    end

    local act = http.formvalue("action") or ""
    if act ~= "check" and act ~= "apply" and act ~= "restore" and act ~= "render" and act ~= "takeover" then
        http.status(400, "Bad Request")
        http.prepare_content("text/plain")
        http.write("Unsupported action\n")
        return
    end

    -- Frontend selection is read from committed UCI only. The request cannot pick
    -- an executable path, and unsaved CBI values are intentionally ignored.
    local frontend = tostring(uci:get("telemt", "web", "tls_terminator") or "external")
    local helpers = {
        haproxy = "/usr/libexec/telemt-web-frontend",
        nginx = "/usr/libexec/telemt-web-nginx"
    }
    local helper = helpers[frontend]
    if not helper or ((act == "render" or act == "takeover") and frontend ~= "haproxy") then
        http.status(409, "No Managed Frontend")
        http.prepare_content("text/plain")
        http.write("Saved TLS frontend is external; no managed action is available\n")
        return
    end

    if sys.call("test -x " .. helper .. " >/dev/null 2>&1") ~= 0 then
        http.status(503, "Service Unavailable")
        http.prepare_content("text/plain")
        http.write("Core helper is missing: " .. helper .. "\n")
        return
    end

    -- act and helper are both selected from fixed whitelists above; no
    -- user-controlled shell fragment reaches sh.
    local raw = sys.exec(helper .. " " .. act .. " 2>&1; rc=$?; printf '\n__TELEMT_RC__%s\n' \"$rc\"") or ""
    local rc = tonumber(raw:match("\n__TELEMT_RC__(%d+)%s*$")) or 1
    raw = raw:gsub("\n__TELEMT_RC__%d+%s*$", "")

    sys.call(string.format("logger -t telemt 'WebUI: WEB %s frontend %s rc=%d'", frontend, act, rc))
    if rc ~= 0 then http.status(409, "Frontend Action Failed") end
    http.prepare_content("text/plain")
    http.write(raw ~= "" and (raw .. "\n") or (rc == 0 and "OK\n" or "FAILED\n"))
end

function web_qr()
    local http = require "luci.http"
    local sys = require "luci.sys"
    local uci = require("luci.model.uci").cursor()

    local profile = http.formvalue("profile") or ""
    if not profile:match("^[A-Za-z0-9_]+$") then
        http.status(400, "Bad Request")
        http.prepare_content("text/plain")
        http.write("Invalid profile id\n")
        return
    end

    local p = uci:get_all("telemt", profile)
    if not p or p[".type"] ~= "web_profile" then
        http.status(404, "Not Found")
        http.prepare_content("text/plain")
        http.write("WEB profile not found\n")
        return
    end

    local user = tostring(p.user or "")
    local vhost_name = tostring(p.vhost or "")
    local mode = tostring(p.secret_mode or "dd")
    if not user:match("^[A-Za-z0-9_]+$") or not vhost_name:match("^[A-Za-z0-9_-]+$") or (mode ~= "plain" and mode ~= "dd") then
        http.status(409, "Invalid Profile")
        http.prepare_content("text/plain")
        http.write("WEB profile is incomplete\n")
        return
    end

    local u = uci:get_all("telemt", user)
    local secret = u and tostring(u.secret or "") or ""
    if not u or u[".type"] ~= "user" or #secret ~= 32 or not secret:match("^[0-9A-Fa-f]+$") then
        http.status(409, "Invalid User")
        http.prepare_content("text/plain")
        http.write("Shared user or secret is invalid\n")
        return
    end

    local host = nil
    local base_path = ""
    uci:foreach("telemt", "web_vhost", function(s)
        if not host and tostring(s.name or "") == vhost_name then
            base_path = tostring(s.base_path or "")
            local h = tostring(s.host or ""):lower()
            if h:match("^[A-Za-z0-9][A-Za-z0-9%.%-]*[A-Za-z0-9]$") and h:find("%.") then host = h end
        end
    end)
    if not host then
        http.status(409, "Invalid VHost")
        http.prepare_content("text/plain")
        http.write("WEB vhost is missing or invalid\n")
        return
    end

    if sys.call("command -v qrencode >/dev/null 2>&1") ~= 0 then
        http.status(503, "Service Unavailable")
        http.prepare_content("text/plain")
        http.write("qrencode is not installed\n")
        return
    end

    local link = require("luci.model.telemt_web_link").format(host, base_path, secret, mode)
    if not link then
        http.status(409, "Invalid WEB link")
        http.prepare_content("text/plain")
        http.write("WEB link parameters are invalid\n")
        return
    end
    -- OpenWrt qrencode can lack PNG support even when it exits successfully.
    local svg = sys.exec(string.format("qrencode -t SVG -s 4 -m 4 -o - %s 2>/dev/null", require("luci.util").shellquote(link))) or ""
    if not svg:find("<svg", 1, true) or not svg:find("</svg>", 1, true) then
        http.status(500, "QR Generation Failed")
        http.prepare_content("text/plain")
        http.write("qrencode failed\n")
        return
    end

    http.header("Cache-Control", "no-store")
    http.header("Pragma", "no-cache")
    http.prepare_content("image/svg+xml")
    http.write(svg)
end

-- Fixed-action WEB lifecycle controller. The API process fence is always read
-- immediately before the command; callers cannot provide runtime_instance.
function web_lifecycle()
    local http = require "luci.http"
    local sys = require "luci.sys"
    local uci = require("luci.model.uci").cursor()
    local json = require "luci.jsonc"
    local function response(code, text)
        http.status(code)
        http.header("Cache-Control", "no-store")
        http.prepare_content("text/plain")
        http.write(text .. "\n")
    end
    if http.getenv("REQUEST_METHOD") ~= "POST" or
       http.getenv("HTTP_X_REQUESTED_WITH") ~= "XMLHttpRequest" then
        return response(403, "Authenticated XHR POST required")
    end
    local action = http.formvalue("action") or ""
    if action ~= "status" and action ~= "pause" and action ~= "drain" and action ~= "resume" then
        return response(400, "Invalid action")
    end
    if sys.call("command -v curl >/dev/null 2>&1") ~= 0 then
        return response(503, "curl is required for WEB lifecycle controls")
    end
    local port = tostring(uci:get("telemt", "general", "api_port") or "9091")
    if not port:match("^%d+$") or tonumber(port) < 1 or tonumber(port) > 65535 then
        return response(409, "Invalid API port")
    end
    local origin = "http://127.0.0.1:" .. port
    local status_raw = sys.exec("curl -fsS --max-time 4 " .. string.format("%q", origin .. "/v1/runtime/web/status") .. " 2>/dev/null")
    local status = json.parse(status_raw or "")
    if type(status) ~= "table" then return response(503, "WEB runtime status unavailable") end
    if action == "status" then
        local payload = json.stringify(status)
        return response(200, payload or "{}")
    end
    local d = type(status.data) == "table" and status.data or status
    local rt = type(d.runtime) == "table" and d.runtime or {}
    local instance = rt.runtime_instance
    if type(instance) ~= "string" or not instance:match("^[0-9a-f]+$") or #instance ~= 32 then
        return response(409, "Runtime identity unavailable; refusing lifecycle action")
    end
    if action == "drain" and http.formvalue("confirm") ~= "drain" then
        return response(400, "Drain confirmation required")
    end
    local endpoint = origin .. "/v1/runtime/web/lifecycle/" .. action
    local payload = json.stringify({runtime_instance=instance, timeout_secs=(action == "drain" and 30 or nil)})
    if type(payload) ~= "string" then return response(500, "Could not encode request") end
    local cmd = "curl -sS --max-time 8 -X POST -H 'Content-Type: application/json' --data-binary " ..
        string.format("%q", payload) .. " " .. string.format("%q", endpoint) ..
        " -w '\\nHTTP_STATUS:%{http_code}' 2>/dev/null"
    local raw = sys.exec(cmd) or ""
    local code = tonumber(raw:match("HTTP_STATUS:(%d+)%s*$")) or 0
    raw = raw:gsub("HTTP_STATUS:%d+%s*$", "")
    if code < 200 or code >= 300 then
        return response(409, "Telemt rejected " .. action .. " (HTTP " .. code .. "): " .. raw:sub(1, 512))
    end
    return response(200, raw:sub(1, 4000))
end
