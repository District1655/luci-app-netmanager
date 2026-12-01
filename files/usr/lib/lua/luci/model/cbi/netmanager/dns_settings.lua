-- 上网设置插件 - CBI 表单模型
-- 原 DNS 设置模块，v1.6.1 扩展为上网设置：WAN口上网方式 + LAN口地址 + DNS设置
-- 绑定 /etc/config/network + /etc/config/dnssettings

local m, s, o

-- v1.8.4：模块级 trim（IPv6 模式读取运行时配置用）
local function trim(s) return (s or ""):gsub("^%s+", ""):gsub("%s+$", "") end

-- ============================================================
-- 第一部分：上网设置（WAN口 + LAN口，绑定 network 配置）
-- v1.6.1：隐藏 Map 级别标题栏，统一用 section 级别标题（灰色标题栏）
-- ============================================================
m = Map("network", nil, nil)
m.pageaction = false  -- v1.8.6：关闭本 Map 默认保存按钮，统一由底部「应用配置」提交

-- v1.4.6 修复：CBI 页面缺少页内导航，注入导航模板
m:append(Template("netmanager/cbi_nav"))
-- v1.9.2：卡片式页签栏（WAN/LAN与IPv6/DNS转发/DoH/操作），说明文案移入页签栏下方
m:append(Template("netmanager/dns_tabs"))

-- ---------- WAN 口上网方式 ----------
s = m:section(NamedSection, "wan", "interface", translate("WAN 口上网方式"),
    translate("路由器接入互联网的方式，PPPoE 拨号 / DHCP 自动获取 / 静态 IP。"))

o = s:option(ListValue, "proto", translate("上网方式"))
o:value("pppoe", translate("PPPoE 拨号"))
o:value("dhcp", translate("DHCP 自动获取"))
o:value("static", translate("静态 IP"))
o.default = "dhcp"
o.rmempty = false

-- PPPoE 拨号
o = s:option(Value, "username", translate("PPPoE 账号"))
o:depends("proto", "pppoe")
o.placeholder = "宽带账号"

o = s:option(Value, "password", translate("PPPoE 密码"))
o:depends("proto", "pppoe")
o.password = true
o.placeholder = "宽带密码"

-- 静态 IP
o = s:option(Value, "ipaddr", translate("IP 地址"))
o:depends("proto", "static")
o.datatype = "ip4addr"
o.placeholder = "192.168.1.100"

o = s:option(Value, "netmask", translate("子网掩码"))
o:depends("proto", "static")
o.datatype = "ip4addr"
o.placeholder = "255.255.255.0"

o = s:option(Value, "gateway", translate("网关"))
o:depends("proto", "static")
o.datatype = "ip4addr"
o.placeholder = "192.168.1.1"

o = s:option(DynamicList, "dns", translate("WAN 口 DNS"))
o:depends("proto", "static")
o.datatype = "ip4addr"
o.placeholder = "223.5.5.5"
o.description = translate("静态 IP 模式下手动指定 DNS，可添加多个")

-- ============================================================
-- IPv6 获取与分发（v1.8.6：独立 Map，渲染在 WAN 上网方式之后、LAN 口地址之前）
-- 页面顺序：WAN上网方式 → IPv6获取分发 → LAN口地址 → WAN-DNS → LAN-DNS → dnsmasq → 操作
-- CBI 每个 Map 绑定单一配置、写入只走本 Map 配置，交错顺序需拆成多 Map 按序渲染。
-- ============================================================
local m_v6 = Map("dnssettings", nil, nil)
m_v6.pageaction = false  -- v1.8.6：关闭默认保存按钮

-- ---------- IPv6 获取与分发模式 ----------
-- 与 iStoreOS 原生网络管理共用同一套 dhcp.lan / network.wan6 配置，两边互通：
-- 这里改的模式，原生「网络→接口→LAN→DHCP服务器→IPv6设置」里同步可见，反之亦然。
-- 选项值存 dnssettings.ipv6，点「应用配置」时由 dnssettings-apply.sh 翻译写入 dhcp/network。
s = m_v6:section(NamedSection, "ipv6", "dnssettings", translate("IPv6 获取与分发"),
    translate("管理 WAN 口 IPv6 前缀获取（PD）与 LAN 口 IPv6 分发模式。配置写入 iStoreOS 原生网络管理同一套参数，互不冲突。"))

o = s:option(ListValue, "wan_prefix", translate("WAN 前缀请求长度 (PD)"))
o:value("auto", translate("自动（运营商决定）"))
o:value("60", "/60")
o:value("56", "/56")
o:value("64", "/64")
o:value("no", translate("不请求前缀（关闭 PD）"))
o.default = "auto"
o.rmempty = false
function o.cfgvalue(self, section)
    local v = trim(luci.sys.exec("uci -q get network.wan6.reqprefix 2>/dev/null"))
    return (v ~= "") and v or "auto"
end
o.description = translate("向运营商请求的 IPv6 前缀长度。前缀越短可划分的子网越多；「不请求」则关闭前缀委托。修改后应用会重新协商 wan6。")

o = s:option(ListValue, "lan_mode", translate("LAN 口 IPv6 分发模式"))
o:value("server", translate("服务器模式（RA + DHCPv6 状态化）"))
o:value("slaac", translate("服务器模式（SLAAC 无状态）"))
o:value("relay", translate("中继模式（透传上级路由 IPv6）"))
o:value("disabled", translate("关闭 IPv6 分发"))
o.default = "server"
o.rmempty = false
function o.cfgvalue(self, section)
    local ra = trim(luci.sys.exec("uci -q get dhcp.lan.ra 2>/dev/null"))
    local d6 = trim(luci.sys.exec("uci -q get dhcp.lan.dhcpv6 2>/dev/null"))
    if ra == "relay" or d6 == "relay" then return "relay" end
    if ra == "disabled" and (d6 == "disabled" or d6 == "") then return "disabled" end
    if d6 == "server" then return "server" end
    if ra == "server" then return "slaac" end
    return "server"
end
o.description = translate("服务器模式：由本机给内网设备分配 IPv6（状态化=DHCPv6 分配地址；SLAAC=设备按 RA 前缀自行生成）。中继模式：上级路由已有 IPv6 时透传给内网（需上级支持）。关闭：内网不再分发 IPv6。")

-- ============================================================
-- LAN 口地址（v1.8.6：独立 Map，绑定 network，渲染在 IPv6 之后）
-- ============================================================
local m_lan = Map("network", nil, nil)
m_lan.pageaction = false  -- v1.8.6：关闭默认保存按钮

-- ---------- LAN 口地址设置 ----------
s = m_lan:section(NamedSection, "lan", "interface", translate("LAN 口地址"),
    translate("路由器局域网管理地址与子网掩码，修改后需用新地址登录管理页面。"))

o = s:option(Value, "ipaddr", translate("LAN 口 IP 地址"))
o.datatype = "ip4addr"
o.placeholder = "192.168.1.1"
o.rmempty = false

o = s:option(Value, "netmask", translate("子网掩码"))
o.datatype = "ip4addr"
o.placeholder = "255.255.255.0"
o.rmempty = false

-- ============================================================
-- DNS 设置（绑定 dnssettings 配置）
-- v1.6.1：隐藏 Map 级别标题栏，统一用 section 级别标题（灰色标题栏）
-- ============================================================
local m2 = Map("dnssettings", nil, nil)
m2.pageaction = false  -- v1.8.6：关闭默认「保存并应用」，仅保留自定义「应用配置」按钮

-- ---------- WAN 口上游 DNS ----------
s = m2:section(NamedSection, "wan", "dnssettings", translate("WAN 口上游 DNS"),
    translate("路由器本身解析域名使用的 DNS，PPPoE/DHCP 拨号时生效。"))

o = s:option(Flag, "peerdns", translate("使用运营商下发的 DNS"),
    translate("勾选则使用拨号时运营商自动分配的 DNS；取消则使用下方自定义 DNS。"))
o.default = "0"
o.rmempty = false

-- v1.8.0 修复：原先这四个字段用 o:depends("peerdns", "0")，
-- 但 iStoreOS 24.10 的 CBI 对 Flag「等于0」的依赖判定不成立，
-- 服务端直接不渲染这些选项 —— 页面上看不到也无法配置 WAN DNS，
-- 只能沿用默认值，与实际生效的运营商 DNS 长期不一致。
-- 改为始终显示，并在说明中标注生效条件。
o = s:option(Value, "dns1_v4", translate("IPv4 主 DNS"))
o.datatype = "ip4addr"
o.placeholder = "223.5.5.5"
o.default = "223.5.5.5"
o.description = translate("以下四项仅在未勾选「使用运营商下发的 DNS」时生效")

o = s:option(Value, "dns2_v4", translate("IPv4 备 DNS"))
o.datatype = "ip4addr"
o.placeholder = "119.29.29.29"
o.default = "119.29.29.29"

o = s:option(Value, "dns1_v6", translate("IPv6 主 DNS"))
o.datatype = "ip6addr"
o.placeholder = "2400:3200::1"
o.default = "2400:3200::1"

o = s:option(Value, "dns2_v6", translate("IPv6 备 DNS"))
o.datatype = "ip6addr"
o.placeholder = "2402:4e00::"
o.default = "2402:4e00::"

-- ---------- LAN 口设备 DNS ----------
s = m2:section(NamedSection, "lan", "dnssettings", translate("LAN 口设备 DNS"),
    translate("通过 DHCP/RA 下发给手机、电脑等局域网设备的 DNS 服务器。"))

o = s:option(Flag, "force_dns", translate("强制下发自定义 DNS 给设备"),
    translate("勾选：设备直接使用下方指定的 DNS；取消：设备使用路由器 LAN IP 作为 DNS（走 dnsmasq 缓存转发）。"))
o.default = "1"
o.rmempty = false

o = s:option(Value, "dns1_v4", translate("IPv4 主 DNS"))
o.datatype = "ip4addr"
o.placeholder = "223.5.5.5"
o.default = "223.5.5.5"
o:depends("force_dns", "1")

o = s:option(Value, "dns2_v4", translate("IPv4 备 DNS"))
o.datatype = "ip4addr"
o.placeholder = "119.29.29.29"
o.default = "119.29.29.29"
o:depends("force_dns", "1")

o = s:option(Value, "dns1_v6", translate("IPv6 主 DNS"))
o.datatype = "ip6addr"
o.placeholder = "2400:3200::1"
o.default = "2400:3200::1"
o:depends("force_dns", "1")

o = s:option(Value, "dns2_v6", translate("IPv6 备 DNS"))
o.datatype = "ip6addr"
o.placeholder = "2402:4e00::"
o.default = "2402:4e00::"
o:depends("force_dns", "1")

-- ---------- dnsmasq 全局转发 ----------
s = m2:section(NamedSection, "dnsmasq", "dnssettings", translate("dnsmasq 全局转发"),
    translate("dnsmasq 上游解析服务器，设备走路由器缓存时实际使用的 DNS。"))

o = s:option(Flag, "enable", translate("启用全局转发"),
    translate("将上述 DNS 同时写入 dnsmasq 全局转发列表。"))
o.default = "1"
o.rmempty = false

-- v1.8.0：noresolv —— 解决「页面配置的 DNS」与「首页/实际生效 DNS」不一致
o = s:option(Flag, "noresolv", translate("只用上方转发列表（忽略运营商 DNS）"),
    translate("dnsmasq 默认除转发列表外，还会并用系统 resolv 里的上游（运营商拨号下发、wan6 自动获取、LAN 接口 DNS）。"
        .. "这会让实际解析路径与本页配置不一致。勾选后严格只使用上方列表。"))
o.default = "0"
o.rmempty = false
o:depends("enable", "1")

o = s:option(DynamicList, "forward_v4", translate("IPv4 转发 DNS"))
o.datatype = "ip4addr"
o.placeholder = "223.5.5.5"
o:depends("enable", "1")

o = s:option(DynamicList, "forward_v6", translate("IPv6 转发 DNS"))
o.datatype = "ip6addr"
o.placeholder = "2400:3200::1"
o:depends("enable", "1")

-- ---------- 操作按钮（v1.6.1 移除备份按钮，统一由设置页面备份模块管理） ----------
-- ---------- v1.8.0：实际生效 DNS 只读面板 ----------
-- 首页显示的是运行时真实上游，本页配置的是期望值，二者来源不同容易看着「冲突」。
-- 这里把运行时实际值直接摊开，并标注每项来源，便于对照。
local function _runtime_dns_panel()
    -- iStoreOS 24.10 起 pcdata 迁到 luci.xml，旧路径会打印弃用告警污染页面
    local esc
    local okx, xml = pcall(require, "luci.xml")
    if okx and xml and xml.pcdata then
        esc = function(s) return xml.pcdata(tostring(s or "")) end
    else
        local util = require "luci.util"
        esc = function(s) return util.pcdata(tostring(s or "")) end
    end
    local function trim(s) return (s or ""):gsub("^%s+", ""):gsub("%s+$", "") end

    -- v1.9.4：四项 UCI 读取合并为一次 shell 调用（此前每次渲染起 5 个进程）
    local raw = luci.sys.exec(
        "printf 'SRV=%s\\nNR=%s\\nOPT4=%s\\nOPT6=%s\\n' " ..
        "\"$(uci -q get dhcp.@dnsmasq[0].server 2>/dev/null)\" " ..
        "\"$(uci -q get dhcp.@dnsmasq[0].noresolv 2>/dev/null)\" " ..
        "\"$(uci -q get dhcp.lan.dhcp_option 2>/dev/null)\" " ..
        "\"$(uci -q get dhcp.lan.dns 2>/dev/null)\"; " ..
        "echo '---AUTO---'; cat /tmp/resolv.conf.d/resolv.conf.auto 2>/dev/null") or ""
    local head, auto = raw:match("^(.-)%-%-%-AUTO%-%-%-\n?(.*)$")
    head = head or raw
    auto = auto or ""
    local function field(k) return trim(head:match(k .. "=([^\n]*)") or "") end
    -- dnsmasq 实际转发列表 / 系统 resolv 上游 / 下发给 LAN 设备的 DNS
    local srv, nr = field("SRV"), field("NR")
    local opt4, opt6 = field("OPT4"), field("OPT6")

    local html = "<div style='background:#f8fafc;border:1px solid #e5e7eb;border-radius:6px;padding:10px 12px;margin:8px 0;font-size:12px;line-height:1.9;'>"
    html = html .. "<b style='color:#374151;'>当前实际生效的 DNS（运行时读取，非本页配置值）</b><br>"
    html = html .. "<span style='color:#6b7280;'>路由器自身解析：</span> dnsmasq (127.0.0.1) → "
    if srv ~= "" then
        html = html .. "<code>" .. esc(srv) .. "</code>"
    else
        html = html .. "<i>未配置转发列表</i>"
    end
    if nr == "1" then
        html = html .. " <span style='color:#059669;'>[noresolv=1，只用上述列表]</span>"
    else
        html = html .. " <span style='color:#d97706;'>[noresolv=0，还会并用下方系统上游]</span>"
    end
    html = html .. "<br><span style='color:#6b7280;'>系统 resolv 上游（首页数据来源）：</span><br>"
    html = html .. "<pre style='margin:4px 0;padding:6px 8px;background:#fff;border:1px solid #e5e7eb;border-radius:4px;max-height:160px;overflow:auto;'>"
    html = html .. esc(trim(auto) ~= "" and auto or "(空)") .. "</pre>"
    html = html .. "<span style='color:#6b7280;'>下发给内网设备：</span> IPv4 <code>"
        .. esc(opt4 ~= "" and opt4 or "(未下发，设备用路由器 IP)")
        .. "</code> ／ IPv6 <code>" .. esc(opt6 ~= "" and opt6 or "(未下发)") .. "</code>"
    html = html .. "</div>"
    return html
end

-- v1.9.0：WAN 侧加密 DNS（DoH）可选能力
-- 开启才按需拉取 https-dns-proxy 依赖；dnsmasq 切换/还原复用包 init 机制
-- v1.9.1：上游地址可自定义（默认阿里+腾讯）；测试一键测全部上游
-- v1.9.4：应用入口统一为页签栏常驻「应用配置」（全页唯一），本节不再有独立应用按钮
s = m2:section(NamedSection, "doh", "dnssettings", translate("WAN 侧加密 DNS（DoH）"))
s.description = translate("可选能力：开启后路由器自身发出的 DNS 查询走 DoH 加密上游（IPv4/IPv6 均加密），上游地址可自定义，默认阿里+腾讯；不开启不安装任何额外依赖。全部上游挂时自动回退明文 DNS，恢复后自动切回。")

o = s:option(DummyValue, "_doh_state", translate("当前状态"))
o.rawhtml = true
o.rmempty = false  -- v1.9.2：展示项不参与保存，避免提交时 uci delete 报「没有可删除的相关项目」
o.cfgvalue = function()
    local out = luci.sys.exec("/usr/sbin/netmanager doh_status 2>/dev/null") or ""
    local en = out:match("ENABLED=(%d)") or "0"
    local run = out:match("RUNNING=(%d+)") or "0"
    local fb = out:match("FALLBACK_ACTIVE=(%d)") or "0"
    local ups = out:match("UPSTREAMS=(%d+)") or "0"
    local mode = out:match("DNSMASQ_MODE=(%w+)") or "plaintext"
    if en ~= "1" then return "未开启（明文 DNS）" end
    if fb == "1" then return "<b style='color:#e6a23c'>已开启，但上游全挂，当前已回退明文 DNS</b>" end
    if mode == "doh" and tonumber(run) >= 1 then
        return "<b style='color:#67c23a'>已开启，DoH 生效中（上游 " .. ups .. " 条／进程 " .. run .. " 个）</b>"
    end
    return "已开启，但服务未运行（看门狗将自动自愈）"
end

o = s:option(Flag, "enable", translate("启用 WAN 侧加密 DNS"))
o.default = o.disabled
o.rmempty = false

o = s:option(DynamicList, "upstream", translate("DoH 上游地址"))
o.placeholder = "https://dns.alidns.com/dns-query"
o.rmempty = false
o.description = translate("每行一个 https:// 开头的 DoH 地址，默认阿里+腾讯双上游，可增删自定义（建议 2~4 条）。每条地址对应一个本地加密代理实例，修改后点页面右上方「应用配置」生效。")
o.validate = function(self, value)
    if type(value) ~= "table" or #value == 0 then
        return nil, translate("至少保留一条 DoH 上游地址")
    end
    local seen = {}
    for _, v in ipairs(value) do
        v = v:gsub("^%s+", ""):gsub("%s+$", "")
        if not v:match("^https://%S+$") or v:find("[\"'\\%s]") then
            return nil, translate("上游地址必须以 https:// 开头且不含空格/引号：") .. v
        end
        if seen[v] then
            return nil, translate("上游地址重复：") .. v
        end
        seen[v] = true
    end
    return value
end

o = s:option(Flag, "hijack53", translate("强制接管 LAN 口 53 端口（DNS 劫持）"))
o.default = o.disabled
o.rmempty = false
o.description = translate("风险提示：开启后 LAN 内设备所有 53 端口请求（含指向内网其他 DNS 服务器，如 AdGuard）都会被拉回路由器，内网自建 DNS 的分流/过滤将失效；路由器 DNS 故障时影响面扩大到全网（看门狗回退可缓解）。仅接管 53，不干扰客户端自带 DoH/DoT（443/853）。默认关闭，仅在需要防止设备绕过路由器 DNS 时开启。")

o = s:option(Flag, "strict", translate("严格模式（上游全挂时不回退明文）"))
o.default = o.disabled
o.rmempty = false
o.description = translate("开启后全部 DoH 上游均不可用时仅告警、不回退明文（期间解析可能失败）；关闭则自动回退明文保证可用性，恢复后自动切回 DoH。")

o = s:option(Button, "_doh_test", translate("测试上游"))
o.inputtitle = translate("测试上游")
o.inputstyle = "action"
o.rmempty = false  -- v1.9.2：按钮不存 UCI，禁 remove 防误报保存失败
o.description = translate("一键测试全部已保存的 DoH 上游与路由器自身解析（直连探测，不受缓存影响）；新改的地址请先点页面右上方「应用配置」再测试。")
o.write = function()
    local out = luci.sys.exec("/usr/sbin/netmanager doh_test 2>&1") or ""
    m2.message = "DoH 测试结果：" .. out:gsub("%c", " "):gsub("%s+", " ")
end

-- v1.9.4：删除本节独立「应用设置」按钮。它只提交 dnssettings 并跑 doh_apply，
-- 能力是页签栏常驻「应用配置」（提交全部 4 个 Map + dnssettings-apply.sh + doh_apply）的子集，
-- 且用户明确要求全页只保留一个总应用入口；保留两个按钮既重复又容易误以为已保存 WAN/LAN 改动。

s = m2:section(NamedSection, "actions", "dnssettings", translate("操作"))
s.description = _runtime_dns_panel()

-- 执行 DNS 脚本并返回结果
local function run_dns_script(script)
    local out = luci.sys.exec(script .. " 2>&1; echo \"__RC__$?\"") or ""
    local rc = tonumber(out:match("__RC__(%-?%d+)")) or -1
    out = out:gsub("__RC__%-?%d+\n?$", "")
    return rc, out
end

-- 输出压缩为单行消息
local function to_one_line(str, max)
    str = (str or ""):gsub("%c", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #str > (max or 300) then str = str:sub(1, max) .. "..." end
    return str
end

o = s:option(Button, "_apply", translate("应用配置"))
o.inputtitle = translate("应用配置")
o.inputstyle = "apply"
o.rmempty = false  -- v1.9.2：按钮不存 UCI，禁 remove 防误报保存失败
o.write = function()
    -- v1.8.6：四个 Map 各持独立 cursor，需逐一提交（WAN/LAN 属 network，IPv6/DNS 属 dnssettings）
    m.uci:commit("network")        -- WAN 上网方式
    m_lan.uci:commit("network")    -- LAN 口地址
    m_v6.uci:commit("dnssettings") -- IPv6 获取分发
    m2.uci:commit("dnssettings")   -- DNS 各节

    -- 执行 DNS 应用脚本
    local ok, rc, out = pcall(run_dns_script, "/usr/sbin/dnssettings-apply.sh")
    if not ok then
        m2.message = "DNS 配置应用执行异常：" .. to_one_line(tostring(rc))
        return
    end

    -- v1.8.0：改用 reload 而非 restart。
    -- restart 会重建 br-lan，导致以 DirectInterface 绑定该网卡的 dropbear
    -- 监听套接字失效（端口仍 LISTEN 但连接被拒），管理 SSH 随之中断。
    -- apply 脚本内部已做 network reload，这里仅在 WAN 口参数确有变化时才重启接口。
    luci.sys.exec("/etc/init.d/network reload >/dev/null 2>&1")

    -- v1.8.1：此处不再做 SSH 自连探测。
    -- dropbear 绑 DirectInterface 时，本机连自身地址走回环路由必然失败，
    -- 探测无法区分"真失效"与"绑定特性"，只会造成无谓重启并踢掉在线会话。
    -- 应用走的是 reload（不重建 br-lan），本就无需重启 dropbear；
    -- 真正重建网卡的场景由 hotplug 96-netmanager-v6sync 按 ifindex 变化处理。

    if rc == 0 then
        -- v1.9.0：收敛 WAN 侧加密 DNS 开关（按需装依赖/启动，或停止并还原明文）
        local dok, drc, dout = pcall(run_dns_script, "/usr/sbin/netmanager doh_apply")
        if dok and drc == 0 then
            m2.message = "配置已应用成功，已写入 /etc/config/ 并重载网络服务（详细输出见「设置 → 运行日志」）"
        else
            m2.message = "加密 DNS 应用失败 (exit=" .. tostring(drc) .. ")：" .. to_one_line(dout)
        end
    else
        m2.message = "配置应用失败 (exit=" .. tostring(rc) .. ")：" .. to_one_line(out)
    end
end
-- v1.9.2：应用按钮统一为页签栏常驻按钮（同一 cbid 键触发本 write），节内不再渲染重复按钮
o.render = function() end

-- v1.6.1 修复：/etc/config/dnssettings 为空或缺失节时，自动初始化默认节
-- v1.8.0 增强：节存在但个别选项缺失时也要补齐（历史版本只建了 wan 节
--              却没写 DNS 值，导致页面显示默认值而实际未生效）
-- v1.9.4：补齐后同步 reload 本 Map 的 cursor。此前用命令行 uci 写盘 + commit，
-- 而 cursor 仍是加载时的旧快照，首次安装/升级后第一屏读到空值（页面显示默认值但提交按空处理）。
local function _ensure_dns_defaults()
    local defaults = {
        wan = {
            peerdns = "0",
            dns1_v4 = "223.5.5.5", dns2_v4 = "119.29.29.29",
            dns1_v6 = "2400:3200::1", dns2_v6 = "2402:4e00::",
        },
        lan = {
            force_dns = "1",
            dns1_v4 = "223.5.5.5", dns2_v4 = "119.29.29.29",
            dns1_v6 = "2400:3200::1", dns2_v6 = "2402:4e00::",
        },
        dnsmasq = { enable = "1", noresolv = "0" },
        ipv6 = { lan_mode = "server", wan_prefix = "auto" },
        doh = { enable = "0", strict = "0", hijack53 = "0", fallback_active = "0" },
    }
    local changed = false

    for sec, opts in pairs(defaults) do
        if not m2.uci:get("dnssettings", sec) then
            -- 建节走命令行，避免桥接 cursor 对三参 set 支持不一致
            luci.sys.exec("uci set dnssettings." .. sec .. "=dnssettings")
            changed = true
        end
        for k, v in pairs(opts) do
            if not m2.uci:get("dnssettings", sec, k) then
                -- WAN DNS 缺失时优先沿用 network 现值，避免覆盖用户已有设置
                local cur = nil
                if sec == "wan" then
                    if k == "dns1_v4" then
                        cur = (luci.sys.exec("uci -q get network.wan.dns 2>/dev/null"):match("(%S+)"))
                    elseif k == "dns1_v6" then
                        cur = (luci.sys.exec("uci -q get network.wan6.dns 2>/dev/null"):match("(%S+)"))
                    end
                end
                local val = (cur and cur ~= "") and cur or v
                -- v1.9.4：值来自 network 现值，可能含引号等字符；只接受安全字符集，
                -- 否则回落默认，避免拼进 shell 单引号时被截断/注入
                if not tostring(val):match("^[%w%.:%-_/]+$") then val = v end
                luci.sys.exec("uci set dnssettings." .. sec .. "." .. k .. "='" .. val .. "'")
                changed = true
            end
        end
    end

    if not m2.uci:get("dnssettings", "actions") then
        luci.sys.exec("uci set dnssettings.actions=dnssettings")
        changed = true
    end

    -- 转发列表为空时补默认
    -- 注意：iStoreOS 24.10 的 ucode uci 桥接不提供 cursor:list_add，
    -- 必须走命令行 uci add_list，否则页面加载即报错。
    if not m2.uci:get("dnssettings", "dnsmasq", "forward_v4") then
        luci.sys.exec("uci add_list dnssettings.dnsmasq.forward_v4='223.5.5.5'")
        luci.sys.exec("uci add_list dnssettings.dnsmasq.forward_v4='119.29.29.29'")
        changed = true
    end
    if not m2.uci:get("dnssettings", "dnsmasq", "forward_v6") then
        luci.sys.exec("uci add_list dnssettings.dnsmasq.forward_v6='2400:3200::1'")
        luci.sys.exec("uci add_list dnssettings.dnsmasq.forward_v6='2402:4e00::'")
        changed = true
    end

    -- v1.9.1：DoH 上游列表缺失时补默认（阿里+腾讯），老版本升级兼容
    if not m2.uci:get("dnssettings", "doh", "upstream") then
        luci.sys.exec("uci add_list dnssettings.doh.upstream='https://dns.alidns.com/dns-query'")
        luci.sys.exec("uci add_list dnssettings.doh.upstream='https://doh.pub/dns-query'")
        changed = true
    end

    if changed then
        luci.sys.exec("uci commit dnssettings")
        pcall(function() m2.uci:load("dnssettings") end)
    end
end
_ensure_dns_defaults()

return m, m_v6, m_lan, m2
