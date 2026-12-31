-- Telemt 3.5.6 WEB integration for the legacy Users CBI model.
-- Keeps config user as the single user database while surfacing WEB bindings,
-- WEB links/QR and atomic user+WEB-profile deletion in the existing Users tab.

local sys = require "luci.sys"
local dsp = require "luci.dispatcher"
local uci = require("luci.model.uci").cursor()

local M = {}
local web_link = require "luci.model.telemt_web_link"

local function jsq(s)
    s = tostring(s or "")
    s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\r", "\\r"):gsub("\n", "\\n")
    s = s:gsub("<", "\\u003c"):gsub(">", "\\u003e"):gsub("&", "\\u0026")
    return '"' .. s .. '"'
end

local function build_web_data()
    local vhosts = {}
    uci:foreach("telemt", "web_vhost", function(s)
        local name = tostring(s.name or "")
        local host = tostring(s.host or ""):lower()
        if name ~= "" and host ~= "" and tostring(s.enabled or "1") ~= "0" then
            vhosts[name] = {host = host, base_path = tostring(s.base_path or "")}
        end
    end)

    local users = {}
    uci:foreach("telemt", "web_profile", function(p)
        local user = tostring(p.user or "")
        if user == "" then return end
        local list = users[user]
        if not list then list = {}; users[user] = list end

        local sid = tostring(p[".name"] or "")
        local vhost = tostring(p.vhost or "")
        local mode = tostring(p.secret_mode or "dd")
        local enabled = tostring(p.enabled or "1") ~= "0"
        local binding = vhosts[vhost]
        local host = binding and binding.host or nil
        local ud = uci:get_all("telemt", user)
        local secret = ud and tostring(ud.secret or "") or ""
        local user_enabled = ud and tostring(ud.enabled or "1") ~= "0"
        local link = nil

        if enabled and user_enabled and host and #secret == 32 and secret:match("^[0-9A-Fa-f]+$") and (mode == "plain" or mode == "dd") then
            link = web_link.format(host, binding.base_path, secret, mode)
        end

        list[#list + 1] = {
            section = sid,
            vhost = vhost,
            host = host or "",
            mode = mode,
            enabled = enabled,
            link = link
        }
    end)
    return users
end

local function web_data_js(users)
    local out = { "{" }
    local first_user = true
    for user, profiles in pairs(users) do
        if not first_user then out[#out + 1] = "," end
        first_user = false
        out[#out + 1] = jsq(user) .. ":["
        for i, p in ipairs(profiles) do
            if i > 1 then out[#out + 1] = "," end
            out[#out + 1] = "{section:" .. jsq(p.section) .. ",vhost:" .. jsq(p.vhost) .. ",host:" .. jsq(p.host) .. ",mode:" .. jsq(p.mode) .. ",enabled:" .. (p.enabled and "true" or "false") .. ",link:" .. (p.link and jsq(p.link) or "null") .. "}"
        end
        out[#out + 1] = "]"
    end
    out[#out + 1] = "}"
    return table.concat(out)
end

function M.attach(m)
    if not m then return m end

    -- Capture only users that existed when this form was loaded. The
    -- before-save pass also covers removal through Map:del (#55).
    local known = {}
    m.uci:foreach("telemt", "user", function(u) known[u[".name"]] = true end)
    local previous = m.on_before_save
    function m.on_before_save(self)
        if previous then previous(self) end
        local doomed = {}
        self.uci:foreach("telemt", "web_profile", function(p)
            if known[p.user] and self.uci:get("telemt", p.user) ~= "user" then
                doomed[#doomed+1] = p[".name"]
            end
        end)
        for _, sid in ipairs(doomed) do
            assert(self.uci:delete("telemt", sid), "Cannot remove WEB binding")
        end
    end

    local user_section = nil
    for _, child in ipairs(m.children or {}) do
        if child.sectiontype == "user" then user_section = child; break end
    end

    if user_section then
        local base_remove = user_section.remove
        user_section.remove = function(self, section)
            local doomed = {}
            self.map.uci:foreach("telemt", "web_profile", function(p)
                if tostring(p.user or "") == tostring(section or "") then
                    doomed[#doomed + 1] = p[".name"]
                end
            end)
            for _, sid in ipairs(doomed) do assert(self.map.uci:delete("telemt", sid), "Cannot remove WEB binding") end
            if #doomed > 0 then
                sys.call(string.format("logger -t telemt %q", "WebUI: deleting user " .. tostring(section) .. " with " .. #doomed .. " WEB binding(s)"))
            end
            if base_remove then return base_remove(self, section) end
            return nil
        end
    end

    local data = build_web_data()
    local data_js = web_data_js(data)
    local qr_base = dsp.build_url("admin", "services", "telemt", "web_qr")

    local html = [[<script src="/luci-static/resources/telemt-qr.js?v=3518r1"></script>
<style>
.telemt-web-user-box { margin-top:6px; padding-top:6px; border-top:1px dashed rgba(128,128,128,.25); font-size:11px; }
.telemt-web-user-summary { display:flex; align-items:center; gap:5px; cursor:pointer; user-select:none; }
.telemt-web-user-badge { display:inline-block; padding:2px 6px; border-radius:4px; border:1px solid rgba(0,105,214,.35); background:rgba(0,105,214,.08); color:#0069d6; font-weight:bold; white-space:nowrap; }
.telemt-web-user-none { opacity:.55; font-size:11px; margin-top:5px; }
.telemt-web-profile-row { margin-top:5px; padding:5px; border-radius:4px; background:rgba(128,128,128,.05); border:1px solid rgba(128,128,128,.15); }
.telemt-web-profile-meta { opacity:.75; margin-bottom:3px; white-space:normal; }
.telemt-web-link-out { width:100%; box-sizing:border-box; font-family:monospace; font-size:10px; height:28px; background:transparent; color:inherit; border:1px solid rgba(128,128,128,.4); }
.telemt-web-link-actions { display:flex; gap:4px; margin-top:3px; }
.telemt-web-link-actions .cbi-button { height:24px !important; min-height:24px !important; line-height:22px !important; padding:0 8px !important; font-size:11px !important; }

/* Tablet layout: the legacy tblsection is wider than the usable LuCI content
 * area once the sidebar is present.  Keep desktop unchanged, but turn each
 * user row into a two-column card before it starts overflowing horizontally. */
@media screen and (min-width: 769px) and (max-width: 1600px) {
    #cbi-telemt-user .cbi-section-table {
        display:block !important;
        width:100% !important;
        table-layout:fixed !important;
    }
    #cbi-telemt-user .cbi-section-table > thead,
    #cbi-telemt-user .cbi-section-table > tbody > tr.cbi-section-table-titles {
        display:none !important;
    }
    #cbi-telemt-user .cbi-section-table > tbody {
        display:block !important;
        width:100% !important;
    }
    #cbi-telemt-user .cbi-section-table .cbi-section-table-row {
        display:grid !important;
        grid-template-columns:minmax(0, 1fr) minmax(0, 1fr) !important;
        gap:10px 16px !important;
        width:100% !important;
        box-sizing:border-box !important;
        margin:0 0 14px 0 !important;
        padding:12px !important;
        border:1px solid var(--border-color, rgba(128,128,128,.25)) !important;
        border-radius:8px !important;
        background:rgba(128,128,128,.025) !important;
    }
    #cbi-telemt-user .cbi-section-table .cbi-section-table-row > td {
        display:block !important;
        width:auto !important;
        min-width:0 !important;
        max-width:none !important;
        box-sizing:border-box !important;
        padding:0 !important;
        border:0 !important;
        white-space:normal !important;
        vertical-align:top !important;
    }
    #cbi-telemt-user .cbi-section-table .cbi-section-table-row > td[data-title]::before {
        content:attr(data-title) !important;
        display:block !important;
        margin:0 0 4px 0 !important;
        font-size:10px !important;
        line-height:1.2 !important;
        font-weight:700 !important;
        text-transform:uppercase !important;
        letter-spacing:.03em !important;
        opacity:.62 !important;
    }
    #cbi-telemt-user td[data-name="secret"],
    #cbi-telemt-user td[data-name="_stat"],
    #cbi-telemt-user td[data-name="_link"],
    #cbi-telemt-user td.cbi-section-actions {
        grid-column:span 2 !important;
    }
    #cbi-telemt-user td[data-name="secret"] .telemt-sec-wrap,
    #cbi-telemt-user td[data-name="_link"] .link-wrapper,
    #cbi-telemt-user td[data-name="expire_date"] .telemt-num-wrap,
    #cbi-telemt-user td[data-name="max_tcp_conns"] .telemt-num-wrap,
    #cbi-telemt-user td[data-name="max_unique_ips"] .telemt-num-wrap,
    #cbi-telemt-user td[data-name="data_quota"] .telemt-num-wrap {
        min-width:0 !important;
        max-width:none !important;
        width:100% !important;
    }
    #cbi-telemt-user .user-link-out,
    #cbi-telemt-user .telemt-web-link-out {
        width:100% !important;
        min-width:0 !important;
        max-width:100% !important;
    }
    #cbi-telemt-user .user-flat-stat,
    #cbi-telemt-user .user-flat-stat > div {
        white-space:normal !important;
        flex-wrap:wrap !important;
    }
    #cbi-telemt-user .cbi-section-actions {
        display:flex !important;
        justify-content:flex-start !important;
        align-items:center !important;
        padding-top:4px !important;
    }
}
</style>
<script type="text/javascript">
(function(){
    var webUsers = ]] .. data_js .. [[;
    var qrBase = ]] .. jsq(qr_base) .. [[;

    function userFromRow(row) {
        var sec = row && row.querySelector('input[name*=".secret"]');
        if (!sec) return null;
        var m = sec.name.match(/cbid\.telemt\.([^.]+)\.secret/);
        return m ? m[1] : null;
    }

    function copyText(text, btn) {
        if (!text) return;
        function done(){ var old=btn.value; btn.value='Copied!'; setTimeout(function(){btn.value=old;},1200); }
        if (navigator.clipboard && window.isSecureContext) navigator.clipboard.writeText(text).then(done).catch(function(){});
        else {
            var ta=document.createElement('textarea'); ta.value=text; ta.style.position='fixed'; ta.style.left='-9999px'; document.body.appendChild(ta); ta.select();
            try { document.execCommand('copy'); done(); } catch(e){} document.body.removeChild(ta);
        }
    }

    function injectWebUsers() {
        var rows=document.querySelectorAll('#cbi-telemt-user .cbi-section-table-row:not(.cbi-row-template), #cbi-telemt-user tr.cbi-row:not(.cbi-row-template), #cbi-telemt-user div.cbi-row:not(.cbi-row-template)');
        rows.forEach(function(row){
            if (row.querySelector('.telemt-web-user-box') || row.querySelector('.telemt-web-user-none')) return;
            var user=userFromRow(row); if(!user) return;
            var wrap=row.querySelector('.link-wrapper'); if(!wrap) return;
            var profiles=webUsers[user] || [];
            if (!profiles.length) {
                var none=document.createElement('div'); none.className='telemt-web-user-none'; none.textContent='WEB: —'; wrap.appendChild(none); return;
            }

            var box=document.createElement('details'); box.className='telemt-web-user-box'; box.setAttribute('data-web-bindings', String(profiles.length));
            var sum=document.createElement('summary'); sum.className='telemt-web-user-summary';
            var badge=document.createElement('span'); badge.className='telemt-web-user-badge'; badge.textContent='WEB: ' + profiles.length + (profiles.length===1 ? ' profile' : ' profiles'); sum.appendChild(badge); box.appendChild(sum);

            profiles.forEach(function(p){
                var pr=document.createElement('div'); pr.className='telemt-web-profile-row';
                var meta=document.createElement('div'); meta.className='telemt-web-profile-meta';
                meta.textContent=(p.host || p.vhost || p.section) + ' · ' + String(p.mode || '').toUpperCase(); pr.appendChild(meta);
                if (p.link) {
                    var inp=document.createElement('input'); inp.type='text'; inp.readOnly=true; inp.className='telemt-web-link-out'; inp.value=p.link; inp.addEventListener('click',function(){this.select();}); pr.appendChild(inp);
                    var actions=document.createElement('div'); actions.className='telemt-web-link-actions';
                    var cp=document.createElement('input'); cp.type='button'; cp.className='cbi-button cbi-button-action'; cp.value='Copy WEB'; cp.addEventListener('click',function(){copyText(p.link,cp);}); actions.appendChild(cp);
                    var qr=document.createElement('input'); qr.type='button'; qr.className='cbi-button cbi-button-neutral'; qr.value='QR'; qr.addEventListener('click',function(){window.telemtQR(qrBase + '?profile=' + encodeURIComponent(p.section));}); actions.appendChild(qr); pr.appendChild(actions);
                } else {
                    var off=document.createElement('div'); off.style.opacity='.6'; off.textContent=p.enabled ? 'WEB binding is not active/valid yet' : 'WEB profile disabled'; pr.appendChild(off);
                }
                box.appendChild(pr);
            });
            wrap.appendChild(box);
        });
    }

    document.addEventListener('click', function(e){
        var btn=e.target && e.target.closest ? e.target.closest('#cbi-telemt-user .cbi-button-remove') : null;
        if(!btn) return;
        var row=btn.closest('.cbi-section-table-row') || btn.closest('.cbi-row');
        var user=userFromRow(row); if(!user) return;
        var n=(webUsers[user] || []).length; if(n < 1) return;
        if(!window.confirm('User "' + user + '" is used by ' + n + ' WEB profile' + (n===1?'':'s') + '. Delete the user and all of these WEB bindings?')) {
            e.preventDefault(); e.stopPropagation(); if(e.stopImmediatePropagation) e.stopImmediatePropagation();
        }
    }, true);

    if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',injectWebUsers);
    else injectWebUsers();
    setTimeout(injectWebUsers,250); setTimeout(injectWebUsers,1200);
    if(window.MutationObserver) new MutationObserver(injectWebUsers).observe(document.body,{childList:true,subtree:true});
})();
</script>
]]
    m.description = (m.description or "") .. html
    return m
end

return M
