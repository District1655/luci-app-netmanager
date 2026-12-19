# 网络管理插件 (luci-app-netmanager)

> 版本：v1.9.8
>
> 适配：iStoreOS 25.12+（apk）/ iStoreOS 24.10 及 OpenWrt 23.05+（opkg / ipk），fw4 + nftables，Lua LuCI
>
> 交付：**apk / ipk 双格式** + iStore 收录材料（已向上游提交 PR，**待官方合并**）+ `tar.gz` 一键脚本兜底
>
> 由 **luci-app-fwmanager**（防火墙管理）与 **luci-app-dnssettings**（上网设置）合并而成的网络管理一体化 LuCI 插件。

一站式管理路由器网络：端口转发、防火墙规则、SSH/访问日志、中国 IPv4/IPv6 访问限制、手动黑名单、WAN/LAN 口上网方式与双栈 DNS 统一管理、静态 IP 分配（IPv4/IPv6）、配置备份恢复、插件在线更新、一键卸载。

## 界面预览

![界面预览](docs/images/netmanager-demo.gif)

> 演示图使用**示例数据**渲染（文档专用地址段 198.51.100.x / 2001:db8::/32 与公共 DNS），不含任何真实 WAN IP、IPv6 地址、域名或登录信息。依次为：系统概览（IPv6 状态 / WAN·LAN 双栈 DNS）→ 端口转发（IPv4/IPv6 DNAT 与直连放行）→ IP过滤（中国 IPv4 限制 / 手动白名单）→ 设置。

## 安装方式速览

| 系统 | 包格式 | 安装方式 |
|------|--------|----------|
| iStoreOS 25.12+（apk-tools，无 opkg） | `.apk` | 下载 Release 里的 `.apk` 后 `apk add --allow-untrusted luci-app-netmanager-<ver>-r<rel>.apk`（收录 PR 合并后才可在软件中心直接搜「网络管理」安装） |
| iStoreOS 24.10 / OpenWrt 23.05–24.10（opkg） | `.ipk` | `opkg install luci-app-netmanager_<ver>-r<rel>_all.ipk` |
| 任意（含未适配架构 / 开发机） | `.tar.gz` | 解压后 `sh install.sh` 脚本安装 |

三种方式装完效果一致（菜单「网络管理」，入口 `/cgi-bin/luci/admin/netmanager`）。包均随 Release 发布，文件名带版本与 release 号。

**运行依赖**：本插件是 Lua 版 LuCI 页面，25.12+（ucode LuCI）必须要有 `luci-compat`（会连带 `luci-lua-runtime`）和 `libuci-lua`，否则 controller 注册不上（`No page is registered`）或 CBI 页报 `module 'uci' not found`。`.apk` / `.ipk` 的依赖清单已声明这两个包，正常安装会自动补齐；用 `.tar.gz` + `install.sh` 手动装的，请先执行 `apk add luci-compat libuci-lua`（opkg 系统换成 `opkg install`）。

---

## 功能模块

### 防火墙管理（原 luci-app-fwmanager）

1. **系统概览**：防火墙状态 / 端口统计 / 网络信息 / 快捷操作；IPv6 状态区展示 WAN 全局地址（含完整前缀长度）、PD 委派前缀（按 DHCPv6-PD 实际长度）、LAN 分发地址；DNS 区按「WAN 上游 / LAN 下发」× 「IPv4 / IPv6」四行分开显示，不再混成一串
2. **端口转发管理**：IPv4 / IPv6 DNAT 端口映射统一管理，支持 TCP/UDP/双协议、单端口与端口范围（范围→范围按顺序逐端口对应，列表合并为一条范围规则显示并支持范围级编辑/删除/跟踪；支持范围→单端口，拒绝内外范围长度不一致或单端口→范围）；「IPv6 端口放行（直连）」区独立展示直连放行规则（转发是转发，放行是放行），自动配套规则随映射增删与前缀跟随，支持启用/禁用
3. **防火墙规则管理**：自定义通信规则增删改 + 常用模板一键应用 + 源IP/目的IP 粒度列；IPv6 端口放行规则不在此页（归端口转发页「IPv6 端口放行」区）
4. **SSH 登录日志**：成功/失败记录 + 失败 IP 排行 Top 10 + 自动刷新
5. **端口访问日志**：活跃连接 / 入站出站计数 / 拦截统计
6. **IP过滤（v1.8.19 新增，一级页面）**：中国 IPv4 / IPv6 访问限制、手动黑名单、手动白名单集中在一页（`admin/netmanager/ip_filter`），页内 4 个子页签切换，样式与顶部导航一致
   - **中国 IPv4 访问限制**：仅允许中国大陆 IPv4 访问已开放端口，境外 IPv4 新建连接丢弃；独立 nft 表 `inet netmanager`（fw4 reload 不影响）；订阅链接与 cron 更新计划可自定义；开机 init + WAN hotplug 自愈；旧版 nft 自动降级兼容
   - **中国 IPv6 访问限制**：与 IPv4 版本对称，独立 nft 表 `inet netmanager6`；默认订阅 `https://ispip.clang.cn/all_cn_ipv6.txt`；开机 init + WAN hotplug 自愈
   - **手动黑名单**：IPv4/IPv6 单个 IP 与 CIDR 网段手动拉黑，入站与转发流量直接丢弃；独立 nft 表 `inet netmanager_ban`，条目持久化并开机/WAN 重连自动恢复
   - **手动白名单**：IPv4/IPv6 单个 IP 与 CIDR，条目并入 `china_v4` / `china_v6` 集合，等于给中国IP限制加一份人工允许列表（不受订阅更新影响；仅在中国IP限制启用时生效）
   - **放行上级网关**：自动放行与本机 WAN 同网段的来源，解决光猫/上级网关被误杀（issue #1）
7. **设置**：默认目标 IP / 整插件配置备份（UCI 配置 + 黑名单/白名单列表，恢复后自动重应用规则与 cron） / 插件在线更新 / 运行日志排错 / 一键卸载

### 上网设置（原 luci-app-dnssettings，CBI 标准表单）

8. **上网设置**（v1.9.2 起卡片式页签：WAN 上网 / LAN 与 IPv6 / DNS 转发 / 加密 DNS / 操作与状态，记忆选择；v1.9.3 起页签栏常驻「应用配置」为全页唯一总应用入口，并补载 ui.js 修复固件主题缺失导致的控件不渲染；v1.9.4 起页签按钮用 `data-pane`，避免被 ui.js 当成 CBI 页签而多出一排空白框）：
   - WAN 口上网方式：PPPoE 拨号 / DHCP 自动获取 / 静态 IP
   - LAN 口地址：LAN 口 IP 地址与子网掩码
   - IPv6 获取与分发：WAN 前缀请求长度（PD）+ LAN 分发模式（状态化 / SLAAC / 中继 / 关闭）
   - WAN 口上游 DNS：PPPoE/DHCP 拨号自定义 IPv4/IPv6 DNS，或使用运营商下发（peerdns）
   - LAN 口设备 DNS：通过 DHCP option 6 与 RA 强制下发自定义 DNS，或走路由器缓存
   - dnsmasq 全局转发：统一配置上游解析服务器
   - WAN 侧加密 DNS（DoH，可选）：开关 + 上游地址可自定义（默认阿里+腾讯，每行一条 https:// 地址）；「测试上游」一键直连探测全部上游与路由器解析；改完点页签栏「应用配置」统一生效（v1.9.4 起节内不再有独立应用按钮）；全挂自动回退明文、恢复自动切回（严格模式可选）；53 劫持可选默认关（页面明示风险）；不开启不安装任何额外依赖
   - 配置备份：一键备份当前系统 network/dhcp 配置到 `/root/backup/`
   - 应用配置：一键写入系统并重启 network/dnsmasq/odhcpd
9. **静态 IP 分配（IPv4 + IPv6）**：基于 MAC 绑定 IPv4 地址 / hostid / ip6 / DUID，支持在线客户端一键绑定与解绑、自动合并重复条目、在线状态显示、地址与 hostid 冲突检测；公网 GUA 随运营商前缀变化，静态 IPv6 仅允许绑定 ULA 后缀

### 默认 DNS

| 类型 | 主 DNS | 备 DNS |
|------|--------|--------|
| IPv4 | 223.5.5.5 (阿里) | 119.29.29.29 (腾讯) |
| IPv6 | 2400:3200::1 (阿里) | 2402:4e00:: (腾讯) |

---

## 文件结构

```
luci-app-netmanager/
├── files/
│   ├── usr/sbin/
│   │   ├── netmanager                        # 后端核心脚本（防火墙管理，含日志/更新/备份/卸载）
│   │   ├── dnssettings-apply.sh              # 上网设置应用配置脚本（独立保留）
│   │   └── dnssettings-backup.sh             # 上网设置备份脚本（独立保留）
│   ├── usr/lib/lua/luci/
│   │   ├── controller/netmanager.lua         # LuCI 控制器（菜单+API+multipart上传+上网设置动作）
│   │   ├── model/cbi/netmanager/
│   │   │   ├── dns_settings.lua              # 上网设置 CBI 模型（绑定 /etc/config/dnssettings）
│   │   │   └── dns_staticv6.lua              # 静态 IP 分配 CBI 模型（绑定 dhcp.host）
│   │   └── view/netmanager/
│   │       ├── overview.htm                  # 系统概览
│   │       ├── port_forward.htm              # 端口转发（含「IPv6 端口放行」区）
│   │       ├── firewall_rules.htm            # 规则管理
│   │       ├── ssh_log.htm                   # SSH 日志
│   │       ├── access_log.htm                # 访问日志
│   │       ├── ip_filter.htm                # IP过滤（中国IPv4/6访问限制 + 手动黑名单/白名单，4 个页签）
│   │       ├── settings.htm                  # 设置（默认目标/备份/更新/运行日志/卸载）
│   │       ├── common_head.htm               # 公共样式
│   │       ├── cbi_nav.htm                   # CBI 页面公共导航
│   │       └── nav.htm                       # 公共导航（含上网设置、静态IP分配入口）
│   ├── etc/config/
│   │   ├── netmanager                        # 防火墙模块配置
│   │   └── dnssettings                       # 上网设置模块配置（独立保留）
│   ├── etc/init.d/netmanager-china           # 中国IPv4/IPv6过滤 + 黑名单 开机自启
│   ├── etc/hotplug.d/iface/95-netmanager-china  # WAN上线重应用过滤/黑名单规则
│   └── etc/hotplug.d/iface/96-netmanager-v6sync # WAN上线同步 IPv6 转发目标跟踪
├── tools/
│   ├── build_ipk.py                          # 打 ipk（opkg 系统，tar.gz 外壳，CI/本地通用）
│   ├── build_apk.sh                          # 打 apk（iStoreOS 25.12+，用 openwrt-sdk-mini 的 apk mkpkg）
│   ├── publish_istore.sh                     # 向 istoreos/istore-repo、istoreos/openwrt-app-meta 提 PR
│   └── prune_history.sh                      # 只保留最近 10 个版本的 Tag/Release（KEEP/sort -V 可调）
├── istore/app-meta/
│   ├── Makefile                              # 软件中心卡片元数据模板（PKG_VERSION/PKG_RELEASE 由脚本注入）
│   └── logo.png                              # 软件中心图标（256×256，<50KB）
├── .github/workflows/
│   ├── build.yml                             # 打 tag + 发 Release（tar.gz + changelog 提取）
│   ├── publish-istore.yml                    # Release 后自动构建 ipk/apk + 提 PR 到 iStore 官方仓库
│   ├── prune-history.yml                     # 手动清理历史版本（可改保留数量 / 预演）
│   └── extract_changelog.awk                 # Release body 提取脚本
├── docs/
│   ├── CHANGELOG.md                          # 最近 3 版更新日志（Release body 的来源，CI 自动裁剪）
│   ├── CHANGELOG-archive.md                  # 更早版本归档（被 CHANGELOG 挤出后自动挪进来）
│   ├── istore-publish.md                     # iStore 上架/自动发版配置说明（一次性 Secret + 日常流程）
│   ├── source-full.md                        # 源码全录（自动生成，对应 PROJECT.md 第 5 章索引）
│   └── gen_source_part.py                    # 生成 source-full.md + PROJECT.md 第 5/9 章
├── install.sh                                # 一键安装脚本（支持 SKIP_UHTTPD_RESTART）
├── PROJECT.md                                # 维护者文档（架构/源码全录/发版流程）
└── README.md
```

---

## 安装方法

> 早期说法「iStoreOS 的 `/usr/bin` 只读所以装不了 ipk」已作废。实测真因是 **iStoreOS 25.12 起换成 apk-tools（系统里没有 opkg）**：25.12+ 只能装 apk，24.10 及更早装 ipk。两种包都由 CI 自动产出。

### 方式一：iStore 软件中心（iStoreOS 25.12+）

本插件已按 iStore 收录规范打包（纯 `all` 架构，落 `nas_luci` feed），并向上游提交了收录 PR（`istoreos/istore-repo`、`istoreos/openwrt-app-meta`）。官方合并后即可在 **iStore → 软件中心** 搜索「网络管理 / netmanager」一键安装，卡片图标与简介来自 `istore/app-meta/`。

在官方合并前，等价做法是手动安装 apk（见方式二）。

### 方式二：命令行安装包（推荐，可控版本）

在 [Releases](https://github.com/District1655/luci-app-netmanager/releases) 下载对应包，上传到路由器后执行：

```bash
# iStoreOS 25.12+ / OpenWrt 25.x（apk）
apk add --allow-untrusted luci-app-netmanager-<版本>-r<rel>.apk

# iStoreOS 24.10 / OpenWrt 23.05–24.10（opkg）
opkg install luci-app-netmanager_<版本>-r<rel>_all.ipk

# 卸载（配置会保留，加 --purge / --force-remove 才会连配置一起删）
apk del luci-app-netmanager
opkg remove luci-app-netmanager
```

安装/卸载的钩子已内置：装完自动清 LuCI 缓存、启用并启动 `netmanager-china`、reload uhttpd 重建 nft 规则；卸载时清掉 `inet netmanager` / `netmanager6` / `netmanager_ban` 三张表，`/etc/config/netmanager` 与 `/etc/config/dnssettings` 默认保留（升级时系统会生成 `.apk-new`，属 OpenWrt 配置保护行为，确认后可覆盖）。

### 方式三：一键脚本（未适配架构 / 开发态兜底）

```bash
cd /tmp
tar xzvf luci-app-netmanager-install_v<版本>.tar.gz
chmod +x install.sh
sh install.sh
```

适用于任意 OpenWrt 衍生系统（含 CI 未覆盖的架构），装完左侧菜单出现「网络管理」，浏览器 `Ctrl+Shift+R` 强制刷新。

### 在线更新

「设置」页面的「插件更新 / 在线更新」区块可直接检查并安装最新 Release（`update_check` / `update_apply`，支持镜像加速前缀）；也可上传新的 `tar.gz` 包离线更新，安装成功后延迟 3 秒自动重启 LuCI。

---

## 构建与发版

### 本地出包

```bash
# ipk（tar.gz 外壳，iStore CI 只认这种；ar 格式会被判 invalid）
python3 tools/build_ipk.py --version 1.8.14 --release 1 --files files --out dist

# apk（需要 apk-tools；脚本会自己下 openwrt-sdk-mini 取 mkpkg）
VERSION=1.8.14 RELEASE=1 FILES=files OUT=dist bash tools/build_apk.sh
```

两个脚本固定 mtime、目录 755 / 文件 644、脚本可执行位，产物可直接进 iStore 官方仓库目录结构（`bin/packages/all/nas_luci/`、`bin/apks/all/nas_luci/`）。

### 发版（push main 一条链路到底）

1. 一条命令升版本：`python tools/bump_version.py 1.8.25`——它把**唯一权威源** `files/usr/sbin/netmanager` 的 `PLUGIN_VERSION`（L15）改掉，并同步 README 头部展示行、把更新日志裁到最近 3 版、重生成 `docs/source-full.md` 与 PROJECT 索引。页面页脚、设置页「当前版本」、`install.sh` 横幅、CI 打包都运行时读取这一个值，不再逐处写死
2. （可选）在 [`docs/CHANGELOG.md`](docs/CHANGELOG.md) 顶部手写 `### vX.Y.Z (日期)` 小节——**忘写不会阻塞发版**：CI 会按 `git log` 自动补一节（提交即带 `[skip ci]`，不会触发二次发版），Release body 照样有内容；手写的版本优先，CI 不覆盖已有段落。补完后 CI 自动把超过 3 版的部分挪进 `docs/CHANGELOG-archive.md` 并提交
3. `git push origin main`
4. `build.yml`：从 `PLUGIN_VERSION` 读版本（取不到才回退 README）→ `sh -n` / `luac -p` 门禁 → 补/裁更新日志 → 打 `tar.gz` → 打 tag → 发 Release（body 只有版本号 + 本版更新说明，不再堆功能清单；关闭自动生成的 release notes。tag 已存在则整条跳过，可手动 `workflow_dispatch` 勾 `force`）
5. `publish-istore.yml`（Release published 事件触发）：构建 `ipk` + `apk` → 上传为 Release 资产 → 自动向 `istoreos/istore-repo`（base `pending`）与 `istoreos/openwrt-app-meta`（base `main`）提 PR
6. 官方合并 `pending` 后，上游 `ci-pending.yml` 会把包 cherry-pick 到 main、删同名旧包、刷新索引，软件中心即更新
7. 发版末尾自动清理历史：`tools/prune_history.sh` 只保留版本号最高的 10 个 Tag 与 Release，更早的连 Release 带 tag 一起删（按版本号排序，不是按发布时间；版本文字记录不受影响——最近 3 版在 `docs/CHANGELOG.md`，更早在 `docs/CHANGELOG-archive.md`）

### 回归测试（设备端，只读）

改动前后在真机上跑一遍，全部**只读**：不写 UCI 配置、不 reload 防火墙，跑在正在使用的路由器上也不影响业务。

```sh
# 把仓库拷到设备后（或用待发布脚本做发布前预检）
sh tests/run.sh                      # 语法检查 + 后端单元 + 页面 13 项 + 渲染冒烟
sh tests/run.sh /tmp/netmanager      # 只测指定脚本的后端校验器
```

末行固定输出 `RESULT=ALL_PASS` 或 `RESULT=HAS_FAIL`，见 [`tests/README.md`](tests/README.md)。

### 版本历史保留策略

仓库不无限堆历史版本：`build.yml` 每次发版后调用 `tools/prune_history.sh`，只留最近 10 个。想改数量或先看要删什么：

```bash
# 预演（不删任何东西）
gh workflow run prune-history.yml -f keep=10 -f dry_run=true
# 真删（如改成保留 20 个）
gh workflow run prune-history.yml -f keep=20
```

本地同样可跑（需要 `gh` 已登录）：`KEEP=10 DRY_RUN=1 bash tools/prune_history.sh`。

### 一次性配置（已配好）

仓库 `Settings → Secrets and variables → Actions` 里的 `ISTORE_TOKEN` 是一个 classic PAT（`repo` scope），用于把分支和 PR 推到两个 fork。**不配也能跑**：此时只构建并挂 Release 资产，跳过自动提 PR（日志里会有 notice 提示）。

手工重跑 / 干跑：

```bash
# 只验证构建，不提 PR（会上传 Release 资产，--clobber）
gh workflow run publish-istore.yml -f version=1.8.14 -f release=1 -f dry_run=true

# 同版本重发，换个 release 号即可（1.8.14-r2）
gh workflow run publish-istore.yml -f version=1.8.14 -f release=2
```

细节与常见问题见 [`docs/istore-publish.md`](docs/istore-publish.md)。

---

## 命令行用法

安装后可直接使用 `netmanager` 命令：

```bash
# 系统概览
netmanager overview
netmanager version              # 查看插件版本

# 端口转发
netmanager port_list
netmanager port_add <外部端口> <tcp|udp|both> <目标IP> <ipv4|ipv6|both> [内部端口]
netmanager port_del <外部端口> <协议> [ipv4|ipv6|both]
netmanager port_edit <旧端口> <旧协议> <新端口> <新协议> <目标IP> <类型> [新内部端口]

# IPv6 转发目标跟踪（v1.8.0+，前缀变化自动跟随）
netmanager port_track_v6 <端口> <tcp|udp> <锚点|off>   # 设置/清除 IPv6 跟踪锚点（MAC/主机名/IPv4）
netmanager port_sync_v6 [--quiet]                       # 立即按锚点重算并同步 IPv6 目标地址

# IPv6 网关自愈（v1.8.7+）
netmanager v6gw [--quiet]        # 补 PPPoE 缺失的 IPv6 默认路由，并强制 ra_default=1 宣告网关

# 防火墙规则
netmanager rule_list
netmanager rule_add <名称> <源> <目标> <协议> <端口> <动作> <ipv4|ipv6|any>
netmanager rule_del <索引>
netmanager rule_edit <索引> <名称> <源> <目标> <协议> <端口> <动作> <类型>
netmanager rule_toggle <索引> <1|0>        # 启用/禁用规则（v1.8.13+，端口放行区开关）

# 日志
netmanager ssh_log [条数]
netmanager access_log [筛选端口] [条数]
netmanager block_detail <端口|v4|v6>   # 查看被拦截源 IP 明细（源/协议/端口/次数/最近时间）

# 运行日志
netmanager log_set 1|0          # 开启/关闭运行日志（持久化到UCI）
netmanager log_get [行数]       # 查看最后 N 行运行日志
netmanager log_query [级别] [关键词] [行数]  # 按级别（INFO/WARN/ERROR/DEBUG）与关键词过滤查询
netmanager log_export           # 导出完整运行日志（输出 base64，供前端下载）
netmanager log_clear            # 清空运行日志

# 设置
netmanager settings
netmanager set_default_target <IP>

# 操作
netmanager restart    # 重启防火墙
netmanager reload     # 重载防火墙

# 备份管理
netmanager backup                    # 立即备份整插件配置（5 个 UCI 配置 + /etc/netmanager 黑名单/白名单列表）
netmanager backup_list               # 查看所有备份（自建 netmanager-full-*、导入 netmanager-imported-*、旧版 firewall-*.bak）
netmanager backup_restore <文件名>   # 从备份恢复（三种命名都支持，可传整路径）
netmanager backup_delete <文件名>    # 删除备份
netmanager backup_import <文件名>     # 将已上传的备份包导入备份目录（校验 tar.gz、成员路径与配置内容；v1.9.4 起导入包可在列表里恢复/删除）
netmanager backup_prune [保留数]     # 清理旧的自建备份，默认保留最近 20 份；导入的备份不参与清理

# 插件管理
netmanager upload_file <文件名>      # 上传文件（通过stdin）
netmanager plugin_update <文件名>    # 从上传的包更新插件
netmanager plugin_version <文件名>   # 查看插件包版本信息
netmanager cleanup_uploads           # 清理临时上传文件

# 在线更新（v1.4.1+，从 GitHub Releases 自动检查下载安装）
netmanager update_check              # 检查最新版本（GitHub API → 302重定向两级容错）
netmanager update_apply              # 下载最新 release 资产并自动安装（大小+tar 完整性校验）
netmanager set_update_mirror <url>   # 设置镜像/加速前缀（空=直连），如 https://gh-proxy.com

# 中国IPv4访问限制
netmanager china_filter status                 # 查看状态
netmanager china_filter enable                 # 开启（应用规则 + 装cron + 自启）
netmanager china_filter disable                # 关闭（清规则 + 移cron，保留列表与设置）
netmanager china_filter update                 # 更新IP库并重应用规则
netmanager china_filter set_url <url>          # 自定义订阅链接
netmanager china_filter set_cron "0 4 * * *"   # 自定义更新计划cron
netmanager china_filter allow_wan on|off       # 是否放行 WAN 同网段来源（上级光猫/网关），v1.8.16+

# 中国IPv6访问限制（v1.7.0+）
netmanager china6_filter status                # 查看状态
netmanager china6_filter enable                # 开启（应用规则 + 装cron + 自启）
netmanager china6_filter disable               # 关闭（清规则 + 移cron，保留列表与设置）
netmanager china6_filter update                # 更新IPv6 IP库并重应用规则
netmanager china6_filter set_url <url>         # 自定义IPv6订阅链接
netmanager china6_filter set_cron "0 4 * * *"  # 自定义IPv6更新计划cron

# 手动黑名单（v1.7.0+，支持单IP与CIDR网段）
netmanager blacklist list                      # 查看黑名单条目与规则状态
netmanager blacklist add <IP|CIDR>             # 添加拉黑，如 1.2.3.4 / 10.0.0.0/8 / 2001:db8::/32
netmanager blacklist del <IP|CIDR>             # 移除条目
netmanager blacklist clear [v4|v6|all]         # 清空黑名单
netmanager blacklist apply                     # 重建黑名单 nft 规则

# 静态 IP 绑定（等价于页面在线客户端「一键绑定 / 解绑」）
netmanager static_bind <MAC> [IPv4] [主机名] [DUID]   # 按 MAC 创建 dhcp host 静态绑定
netmanager static_unbind <MAC>                        # 按 MAC 删除全部静态绑定条目

# 上网设置（命令行应用脚本，等价于页面「应用配置」按钮）
/usr/sbin/dnssettings-apply.sh                 # 应用 /etc/config/dnssettings 到系统
/usr/sbin/dnssettings-backup.sh                # 备份 network/dhcp 配置到 /root/backup/

# WAN 侧加密 DNS（DoH 可选能力，v1.9.0+；上游可自定义 v1.9.1+）
netmanager doh_status                          # 开关/回退态/进程数/上游条数/dnsmasq 模式
netmanager doh_enable                          # 开启（按需装 https-dns-proxy + 写配置 + 探测验证）
netmanager doh_disable                         # 关闭（停服务 + 还原明文上游 + 清看门狗 cron）
netmanager doh_apply                           # 按 UCI 开关收敛（幂等，页面「应用配置」调用）
netmanager doh_test                            # 一键直连测试全部已配置上游 + 路由器解析
netmanager doh_watch                           # 看门狗（cron */5）：全挂回退明文、恢复切回、进程自愈

# 卸载插件
netmanager uninstall                # 全删（后端/LuCI/CBI/配置/DNS配置与脚本/CIDR/init/hotplug/nft规则/cron/缓存/插件生成的https-dns-proxy配置）
netmanager uninstall keep           # 保留 /etc/config/netmanager、/etc/netmanager/ 与 /etc/config/dnssettings，其余全删
```

---

## 配置说明

### 防火墙模块：`/etc/config/netmanager`

```
config netmanager 'settings'
    option default_target '192.168.31.196'   # 默认转发目标IP
    option log_days '7'                       # 日志保留天数（预留）
    option log_enable '0'                     # 运行日志开关：0关闭 / 1开启
    option china_filter_enable '0'            # 中国IPv4过滤开关：0关闭 / 1开启
    option china_filter_url 'https://metowolf.github.io/iplist/data/special/china.txt'  # IP库订阅链接
    option china_filter_cron '0 3 * * 0'      # 更新计划cron表达式：默认每周日3点
    option china_filter_last_update ''        # 上次成功下载时间
    option china_filter_count '0'             # 当前列表CIDR条数
    option china6_filter_enable '0'           # 中国IPv6过滤开关：0关闭 / 1开启
    option china6_filter_url 'https://ispip.clang.cn/all_cn_ipv6.txt'  # IPv6 IP库订阅链接
    option china6_filter_cron '0 3 * * 0'     # IPv6 更新计划cron表达式
    option china6_filter_last_update ''       # IPv6 上次成功下载时间
    option china6_filter_count '0'            # IPv6 当前列表CIDR条数
    option update_mirror ''                    # 在线更新镜像/加速前缀（空=直连，需在白名单域名内）
```

> **手动黑名单存储**：条目持久化在 `/etc/netmanager/blacklist_v4.list` 与 `/etc/netmanager/blacklist_v6.list`（每行一个 IP 或 CIDR），无需 UCI 配置，页面增删即时生效。

### 上网设置模块：`/etc/config/dnssettings`

```
config wan 'wan'          # WAN 口上游 DNS（peerdns / dns1_v4 / dns2_v4 / dns1_v6 / dns2_v6）
config lan 'lan'          # LAN 口下发 DNS（force_dns / dns1_v4 / dns2_v4 / dns1_v6 / dns2_v6）
config dnsmasq 'dnsmasq'  # dnsmasq 全局转发（enable / forward_v4 列表 / forward_v6 列表）
config doh 'doh'          # WAN 侧加密 DNS（enable / strict / hijack53 / fallback_active / upstream 列表）
config actions 'actions'  # 操作按钮占位
```

> **上网设置应用原理**：点击「应用配置」后，`dnssettings-apply.sh` 将上述配置写入 `network.wan/wan6`（peerdns/dns/dns6）、`dhcp.lan`（dhcp_option/dns/ra/dhcpv6）与 `dhcp.@dnsmasq[0].server`，然后重启 network/dnsmasq/odhcpd。局域网设备需断开重连网络才能获取新 DNS。

> **中国IPv4过滤原理**：独立 nft 表 `inet netmanager`（与 fw4 分离，fw4 reload 不影响）含 `china_v4` CIDR 集合 + input/forward 两条 base chain(priority -50)，规则 `iifname {wan} ct state new {tcp,udp} ip saddr != @china_v4 drop`。CIDR 列表存 `/etc/netmanager/china_v4.list`，开机 init + WAN 上线 hotplug 自动重应用。兼容新旧 nft：modern(`flags interval, auto-merge` 分片加载) / compat(`flags interval` 单次原子加载 + 逐行回退)。

> **中国IPv6过滤原理（v1.7.0）**：与 IPv4 完全对称，独立 nft 表 `inet netmanager6` 含 `china_v6` 集合 + `china6_input`/`china6_forward` 两条 base chain，规则 `iifname {wan} ct state new {tcp,udp} ip6 saddr != @china_v6 drop`。列表存 `/etc/netmanager/china_v6.list`，默认订阅 `https://ispip.clang.cn/all_cn_ipv6.txt`，同样支持 modern/compat 两种 nft 加载模式。

> **手动黑名单原理（v1.7.0）**：独立 nft 表 `inet netmanager_ban`，`ban_v4`/`ban_v6` 两个 interval 集合支持单 IP 与 CIDR 网段，input/forward 两条 base chain 上分别以 `ip saddr @ban_v4 drop`、`ip6 saddr @ban_v6 drop` 丢弃入站与转发流量。条目持久化在 `/etc/netmanager/blacklist_v4.list`、`blacklist_v6.list`，重启与 WAN 重连后由 init/hotplug 自动恢复。

### 中国 IP 订阅参考源

IPv6（每行一个 CIDR）：

| 源 | 地址 | 说明 |
|----|------|------|
| ispip.clang.cn（默认） | `https://ispip.clang.cn/all_cn_ipv6.txt` | 中国大陆全部 IPv6 地址段，国内直连 |
| china-operator-ip | `https://raw.githubusercontent.com/gaoyifan/china-operator-ip/ip-lists/china6.txt` | 按国内运营商 ASN 自动生成，更新频繁（GitHub raw 直连受限时需镜像） |
| APNIC 原始数据 | `https://ftp.apnic.net/apnic/stats/apnic/delegated-apnic-latest` | 官方分配数据，需自行转换为 CIDR |

IPv4（每行一个 CIDR）：

| 源 | 地址 | 说明 |
|----|------|------|
| metowolf/iplist（默认） | `https://metowolf.github.io/iplist/data/special/china.txt` | 社区维护，格式与插件一致 |
| ispip.clang.cn | `https://ispip.clang.cn/all_cn.txt` | 中国大陆全部 IPv4 地址段，国内直连 |
| china-operator-ip | `https://raw.githubusercontent.com/gaoyifan/china-operator-ip/ip-lists/china.txt` | 按国内运营商 ASN 自动生成 |

---

## 卸载

- Web 界面：「设置」页面 →「卸载插件」区块（支持「保留配置」勾选）
- 命令行：`netmanager uninstall [full|keep]`

卸载会完整清理：后端脚本、LuCI 控制器/CBI 模型/视图、init/hotplug、上网设置应用与备份脚本、nft 规则、cron 任务、配置文件。用户在 `/etc/config/firewall` 中的端口转发与防火墙规则不受影响。

---

## 注意事项

1. DNS「应用配置」会重启网络服务，期间会短暂断网
2. 设备端 DNS 有缓存，重连网络后才会拿到新 DNS
3. v1.4.6+ WAN 接口自动探测（默认路由反查），自定义接口名可在 `dnssettings` 配置 `wan_iface`/`wan6_iface` 显式指定
4. DNS 备份文件保存在 `/root/backup/`，防火墙配置备份保存在 `/root/`
5. 插件在线更新只接受 `.tar.gz` / `.tgz` 安装包（`.ipk`/`.apk` 请走软件中心或 apk/opkg 命令）
6. apk 体系升级时，`/etc/config/netmanager`、`/etc/config/dnssettings` 可能落地成 `*.apk-new`（配置保护），确认新版本无误后再覆盖
7. 卸载默认保留两份 UCI 配置；要彻底清干净用 `netmanager uninstall`（full）

## 更新日志

**更新日志固定保留最近 3 版**：完整记录在 **[`docs/CHANGELOG.md`](docs/CHANGELOG.md)**，更早的版本自动归档到 **[`docs/CHANGELOG-archive.md`](docs/CHANGELOG-archive.md)**。`build.yml` 从 CHANGELOG 提取当前版本段落作为 Release body，**Release 页只放本次更新说明**（功能清单、安装方法、命令行用法统一回本 README 看）。

**最近一版：v1.9.8（2026-12-19）**

- **范围端口转发合并展示**：底层仍是逐端口一一对应的 DNAT，插件列表自动合并回「51115-51117 → 21115-21117」一条范围规则；TCP 与 UDP 范围一致时合并显示为「TCP+UDP」，命中数累加，不用一条一条管理
- **范围级编辑/删除/跟踪**：编辑、删除、IPv6 跟踪锚点均支持按整段范围一次操作，自动覆盖底层拆分的逐端口规则、v6track 锚点与 Allow-IPv6 放行规则
- **映射校验**：内外范围长度必须一致（1-9 → 1-9 允许，1-9 → 1-8 拒绝）；支持范围 → 单个内部端口；拒绝单端口 → 内部范围；前端即时提示 + 后端权威校验

**v1.9.7（2026-12-19）**

- **修复范围端口转发不逐端口对应**：内核 `dnat to ip:a-b` 会把范围内所有外部端口都转到目标范围的第一个端口；现在 `51115-51117→21115-21117` 会按顺序拆成 `51115→21115`、`51116→21116`、`51117→21117` 三条独立 DNAT（IPv4/IPv6 对称）
- **同范围与非法组合处理**：外部=内部范围不再写 `dest_port`（保留各端口原号）；范围→单端口保持单条；外部单端口→内部范围、范围长度不一致直接报错拒绝
- **存量规则自动迁移**：打开页面 / 新增 / 编辑 / 每 10 分钟同步时，自动把旧的「范围→范围」redirect 拆分成逐端口规则，并迁移 v6track 锚点、清理旧放行残留
- **说明**：带端口翻译的映射（如 666→555）由 fw4 `ct status dnat accept` 自动放行，不在「IPv6 端口放行」生成配套规则，属正常现象

**v1.9.6（2026-12-06）**

- **订阅规则自愈兜底**：新增 `china_selfheal` + `*/10` cron——订阅规则只在内核内存里，重启即清空；开机重建若失败，此前会一直瘫到手动启用（真机实测瘫约 15 小时）；现在发现「开关开着但规则缺失」10 分钟内自动重建，并写 syslog 留痕（不受 log_enable 限制）
- **严格跟随开关，保证关得掉**：判定实时读 uci 开关，开关=0 一律不动（哪怕规则缺失）；只重建开关=1 的那一族；判定抽成纯函数 `selfheal_decide`，9 个单测覆盖开/关 × 在/缺全矩阵（关键用例：关+缺失→绝不重建）
- **临时兜底自动迁移**：自动识别并清理 v1.9.5 时期的设备侧临时 `selfheal.sh` 与其 cron（按内容标记识别，防误删同名用户文件），换成内置实现；cron 行尾标记保证「disable 不误删、uninstall 能清掉」，并有单测守护
- **全路径兜底**：install.sh / 开机 boot / v4+v6 enable 都幂等补建自愈 cron；ipk/apk 安装钩子经 boot 路径同样覆盖

**v1.9.5（2026-12-01）**

- **端口转发/防火墙规则全字段后端校验**：外部端口、内部端口、协议、IP 版本、目标地址、动作、区域名逐项校验；坏值不再能写进 `firewall` 配置（此前一个垃圾端口就能让 `fw4 reload` 整体失败，连带之后所有防火墙改动一起丢）
- **编辑 v6 转发时清理旧跟踪锚点**：改端口/协议或改成字面 IPv6 后，旧锚点不再残留（残留会被 5 分钟一次的同步任务把 `dest_ip` 改回锚点值，静默覆盖用户设定）
- **恢复备份先核验快照，不静默覆盖**：会丢配置/丢锚点时返回 `[NEED_CONFIRM]` 拒绝执行，页面二次确认后带 `force=1` 才恢复；`/root/netmanager-audit/audit.log` 记录卸载/恢复/删除/导入
- **中国 IP 列表纯化到数值层**：IPv4 每段 ≤255、前缀 ≤32、拒前导零；IPv6 校验组数/双冒号/每组长度/前缀 ≤128；`compat` 回退改为 fail-closed（有坏行即整体中止，不再"缺段仍生效"误杀国内流量）
- **日志/统计收紧**：`ssh_log`/`access_log` 条数参数强制数字并加引号；LAN 网段按真实掩码计算（非 /24 不再误判）；日志过滤、备份/恢复工作目录改用 `mktemp`
- **回归基线入仓**：新增 `tests/`（`run.sh` 一键串跑、`shell-unit.sh` 后端校验用例、`regress-dns.lua` 页面 13 项、`smoke-render.lua` 渲染冒烟），全部只读，可在生产路由器直接跑

**v1.9.4（2026-12-01）**

- **修复页签栏左侧一排空白灰框**：补载 ui.js 后 `L.ui.tabs` 把带 `data-tab` 的页签按钮当成 CBI 面板，自动生成一条空标题 `cbi-tabmenu`；改用 `data-pane`（与 IP过滤页一致）
- **真正只留一个应用入口**：删除 DoH 节内独立「应用设置」按钮（能力是总「应用配置」的子集），文案统一指向页签栏按钮
- **修复「导入备份」空转**：导入包此前不列出、不能恢复/删除；list/restore/delete 统一白名单并加「导入」徽标，导入补路径预检与同秒防覆盖；`backup_prune` 只清自建备份，不再误删导入包
- **性能/健壮性**：运行时 DNS 面板 5 次进程合并为 1 次；默认值补齐后 reload cursor；补齐值加安全字符集校验；`bump_version.py` 同步 iStore 元数据版本号

**v1.9.3（2026-12-01）**

- **修复 WAN 页签空高框/依赖隐藏失效**：固件 istorenas 主题不引入 ui.js 致 Lua CBI widget 不渲染（固件级缺陷）；新增 cbi_ui_fix.htm 补载 ui.js/cbi.js，上网设置页与静态 IP 页均注入
- **卸载/备份补全**：备份/恢复纳入白名单列表；恢复后 network reload + DoH 收敛；卸载 full 清插件生成的 https-dns-proxy 配置；restore/delete 兼容整路径；同秒备份防覆盖。真机卸载→重装→恢复闭环实测通过


## 许可证

MIT License