-- v1.9.2 验证：rmempty 修复后提交不再触发 uci delete；页签模板可渲染
require("luci.sys")
require("luci.util")
pcall(function() require("luci.config") end)
local i18n = require("luci.i18n")
pcall(function() i18n.setlanguage("zh_cn") end)
local L = i18n.L or {}
L.http = require("luci.http")
L.http.ctx = L.http.ctx or {}
L.ctx = { request_path = {"admin","netmanager","dns"}, request_args = {}, authsession = nil }
L.dispatcher = {
  lang = "zh_cn",
  build_url = function(...) return "/cgi-bin/luci/" .. table.concat({...}, "/") end,
  menu_json = function() return {} end,
  error404 = function() end,
  error500 = function() end,
}
_G.L = L
-- viewns 的 resource 取 _G.L.config.main.resourcebase（真实请求由 dispatcher 注入）
pcall(function() L.config = L.config or require("luci.config") end)
if not L.config or not L.config.main then L.config = { main = { resourcebase = "/luci-static/resources" } } end
local cbi = require("luci.cbi")
local luci = _G.luci or package.loaded.luci
local env = {
  Map=cbi.Map, NamedSection=cbi.NamedSection, TypedSection=cbi.TypedSection,
  Flag=cbi.Flag, DummyValue=cbi.DummyValue, Button=cbi.Button, Value=cbi.Value,
  ListValue=cbi.ListValue, Template=cbi.Template, DynamicList=cbi.DynamicList, TextValue=cbi.TextValue,
  translate=function(s) return s end,
  luci=luci,
}
setmetatable(env, {__index=_G})
local path = "/usr/lib/lua/luci/model/cbi/netmanager/dns_settings.lua"
local f
if setfenv then
  f = assert(loadfile(path)); setfenv(f, env)
else
  f = assert(loadfile(path, "t", env))
end
local res = {f()}
local m, m_v6, m_lan, m2 = res[1], res[2], res[3], res[4]
local fails = 0
local function ck(c, m) if c then print("PASS " .. m) else fails = fails + 1; print("FAIL " .. m) end end
local function find(map, sec, opt)
  for _, s in ipairs(map.children) do
    if s.section == sec then
      if not opt then return s end
      for _, o in ipairs(s.children) do if o.option == opt then return o end end
    end
  end
end
ck(find(m2, "doh", "_doh_apply") == nil, "DOH_SECTION_APPLY_REMOVED")
local ap = find(m2, "actions", "_apply")
ck(ap ~= nil and ap.rmempty == false and ap.render ~= nil, "GLOBAL_APPLY_SINGLE_ENTRY")
for _, k in ipairs({"_doh_state", "_doh_test"}) do
  local o = find(m2, "doh", k); ck(o and o.rmempty == false, "RMEMPTY_FALSE:" .. k)
end
local del_calls = 0
local u = m2.uci; local orig = u.delete
u.delete = function() del_calls = del_calls + 1; return true end
m2.formvalue = function() return nil end
for _, key in ipairs({"doh:_doh_state", "doh:_doh_test", "actions:_apply"}) do
  local sec, opt = key:match("([^:]+):(.+)")
  local o = find(m2, sec, opt)
  o.formvalue = function() return nil end
  pcall(function() o:parse(sec, true) end)
end
u.delete = orig
ck(del_calls == 0, "DISPLAY_BUTTON_NIL_SUBMIT_DELETE_CALLS=" .. del_calls)
local acts = find(m2, "actions"); local desc = acts and acts.description or ""
ck(desc:find("223%.5%.5%.5") ~= nil, "RUNTIME_PANEL_HAS_FORWARD")
ck(desc:find("下发") ~= nil, "RUNTIME_PANEL_HAS_LAN_INFO")
local tpl = require("luci.template")
local buf = {}
local ok = pcall(function() return tpl.Template("netmanager/dns_tabs"):render({ write = function(s) buf[#buf+1] = tostring(s) end }) end)
local html = table.concat(buf, "")
ck(ok and #html > 200, "TABS_TEMPLATE_RENDER bytes=" .. #html)
ck(html:find('data%-tab=') == nil, "TABS_NO_DATA_TAB_ATTR")
local n = 0; for _ in html:gmatch('data%-pane="') do n = n + 1 end
ck(n == 5, "TABS_DATA_PANE_COUNT=" .. n)
ck(html:find('cbid%.dnssettings%.actions%._apply') ~= nil, "TABS_APPLY_SUBMIT_KEY")
local napply = 0; for _ in html:gmatch('value="应用配置"') do napply = napply + 1 end
ck(napply == 1, "TABS_SINGLE_APPLY_BUTTON=" .. napply)
-- DoH 节不应再出现任何应用按钮
local dohsec = find(m2, "doh")
local nbtn = 0
for _, o in ipairs(dohsec.children) do if o.inputstyle == "apply" then nbtn = nbtn + 1 end end
ck(nbtn == 0, "DOH_SECTION_APPLY_STYLE_COUNT=" .. nbtn)
print("REGRESS_FAILS=" .. fails)
