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

-- 1) 展示/按钮选项 rmempty 必须为 false
-- v1.9.4 起 DoH 节内「应用设置」按钮已删除（全页只留一个「应用配置」），此处不再检查 _doh_apply
local targets = { [m2] = { "doh:_doh_state", "doh:_doh_test", "actions:_apply" } }
local checked = 0
for map, list in pairs(targets) do
  for _, key in ipairs(list) do
    local sec, opt = key:match("([^:]+):(.+)")
    local found
    for _, s in ipairs(map.children) do
      if s.section == sec then
        for _, o in ipairs(s.children) do
          if o.option == opt then found = o end
        end
      end
    end
    assert(found, "option not found: " .. key)
    assert(found.rmempty == false, "rmempty not false: " .. key)
    checked = checked + 1
  end
end
print("RMEMPTY_OK=" .. checked)

-- 1b) v1.9.3：节内「应用配置」按钮隐藏（o.render 置空），常驻 submit 仍触发 write
for _, s in ipairs(m2.children) do
  if s.section == "actions" then
    for _, o in ipairs(s.children) do
      if o.option == "_apply" then
        assert(type(o.render) == "function", "apply render override missing")
        local b = {}
        local oldw = L.write
        L.write = function(x) b[#b+1] = tostring(x) end
        local ok2 = pcall(o.render, o, s.section)
        L.write = oldw
        assert(ok2 and #b == 0, "apply render should output nothing")
        assert(type(o.write) == "function", "apply write missing")
        print("SINGLE_APPLY_OK")
      end
    end
  end
end

-- 2) 模拟提交：未点击按钮/展示项 formvalue=nil 时 parse 不得调用 map:del
local delcalls = 0
for _, map in ipairs({m, m_v6, m_lan, m2}) do
  local orig = map.del
  map.del = function(self, ...) delcalls = delcalls + 1; return orig(self, ...) end
end
local simulated = 0
for _, s in ipairs(m2.children) do
  if s.section == "doh" or s.section == "actions" then
    for _, o in ipairs(s.children) do
      if o.option == "_doh_state" or o.option == "_doh_test" or o.option == "_doh_apply" or o.option == "_apply" then
        o.formvalue = function() return nil end
        o:parse(s.section)
        simulated = simulated + 1
      end
    end
  end
end
print("PARSE_SIM=" .. simulated .. " DEL_CALLS=" .. delcalls)

-- 3) 页签模板渲染（viewns 回退到 L.write，注入捕获函数）
local buf = {}
L.write = function(s) buf[#buf+1] = tostring(s) end
local ok, err = pcall(function()
  luci.template.render("netmanager/dns_tabs")
end)
local html = table.concat(buf)
if ok then
  print("TPL_RENDER=ok LEN=" .. #html)
  print("TPL_HAS_NAV=" .. tostring(html:find("nm_dns_subnav", 1, true) ~= nil))
  print("TPL_HAS_APPLY=" .. tostring(html:find("cbid.dnssettings.actions._apply", 1, true) ~= nil))
  print("TPL_HAS_SCRIPT=" .. tostring(html:find("nmDnsTab", 1, true) ~= nil))
  print("TPL_HAS_UIFIX=" .. tostring(html:find("/ui.js", 1, true) ~= nil))
  local js = html:match("<script>(.*)</script>")
  local fh = io.open("/tmp/nm-tabs-extract.js", "w")
  if fh and js then fh:write(js); fh:close(); print("JS_EXTRACT=ok") end
else
  print("TPL_RENDER=FAIL " .. tostring(err))
end
print("V192_SMOKE_DONE")