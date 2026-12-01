# 更新日志（docs/CHANGELOG.md）

> 本文件从 `README.md` 迁出（2026-11-26），现在**只保留最近 3 个版本**；更早的版本自动归档到 [`docs/CHANGELOG-archive.md`](CHANGELOG-archive.md)。
> `build.yml` 从这里提取当前版本段落作为 GitHub Release body（Release 页只放更新说明，不再堆功能清单/安装方法），段落标题格式必须保持 `### vX.Y.Z (日期)`。
> **忘写不影响发版**：CI 会用 `tools/ensure_changelog.py` 按提交记录自动补一节（已存在则不改动，人工写的优先）；补完后再用 `tools/trim_changelog.py` 裁到 3 版。
> `README.md` 只保留「最近三版要点 + 指向本文件的链接」。

> **2026-11-26 工程更新（版本号不变，交付形态与 CI 变更）**：新增 ipk/apk 双格式打包（`tools/`）、iStore 软件中心上架元数据（`istore/app-meta/`）、Release 后自动构建并提 PR 到 `istoreos/istore-repo` 与 `istoreos/openwrt-app-meta` 的流水线（`.github/workflows/publish-istore.yml`）；README 安装章节按 apk/opkg 双体系重写。

### v1.9.5 (2026-12-01)

> 主题：按《项目审查报告》逐项整改——把"能被写坏/被误覆盖/被静默绕过"的地方全部堵上，并加一道只读回归基线。

- **端口转发全字段校验（审查 M1）**：新增 端口规格 / 端口列表 / 转发目标 三个校验器。外部端口与内部端口统一走 `1-65535`、区间端点递增、拒绝 `*-*-*`；目标拒绝 `*`、网段前缀与路径分隔符，IPv4 走数值校验、IPv6 走结构校验、MAC 走格式校验、主机名限安全字符集。此前任意字符串都能落盘，坏值会让 `fw4 reload` 整体失败——连带本次及之后所有防火墙改动一起丢掉。
- **编辑/删除 v6 转发时同步清理跟踪锚点（审查 M2 / L6）**：`port_edit` 改端口或改协议后，旧锚点会变成"孤儿"（仍指向旧端口、每 5 分钟按打卡前缀改写一个不存在的映射）；现按「旧端口 + 旧协议」双条件删除，新增目标为字面 IPv6 时也清掉同名新锚点。锚点生命周期与规则生命周期对齐。
- **恢复备份前先核验快照内容，不做静默覆盖（审查 P1 / L8）**：`backup_restore` 先列包内成员并读出 `netmanager` 配置，统计"快照里有几个配置文件 / 几个 v6 锚点 / 有没有 settings 节"，与当前状态对比；会丢配置或丢锚点时返回 `[NEED_CONFIRM]` 并拒绝执行，页面二次确认后带 `force=1` 才真正恢复，同时把"拒绝/强制"都写进审计。恢复前的自动备份移到守卫之后，不再白跑一次。
- **销毁性操作留痕（审查 L7）**：新增 `/root/netmanager-audit/audit.log`（独立于 `log_enable`、超 256KB 自动留最近 200 行），记录 卸载 / 恢复(含 force) / 删除备份 / 导入备份 / 批量清理，含时间、动作、参数、结果。
- **中国 IP 列表纯化提到数值层（审查 M4）**：IPv4 校验每段 ≤255、前缀 ≤32、拒绝前导零；IPv6 校验组数、`::` 次数、每组 ≤4 位、前缀 ≤128。旧版只做字符集匹配，`999.1.1.1/99` 能进集合——`modern` 模式整批失败，`compat` 模式逐行回退时坏行被跳过，得到一个"缺段但仍生效"的集合，把缺段内的国内地址当境外丢掉。
- **compat 回退改为 fail-closed（审查 M3）**：整批加载失败后逐行回退，只要有一行失败就判定整体失败并中止应用（与 `modern` 一致），不再"少几条也照样下发"。
- **防火墙规则族同样校验（审查 L1 / L2）**：`rule_add` / `rule_edit` 校验动作、协议、IP 版本、端口、区域名；索引必须是数字且节点存在，未命名规则也能删（此前按 name 判断存在性，未命名规则删不掉，`idx` 传错还会误操作别的规则）。
- **日志与统计参数收紧（审查 L3 / L5 / L4）**：`ssh_log` / `access_log` 的条数参数强制纯数字并加引号（此前非法值会被 `tail`/`head` 当选项或文件名）；LAN 网段改为按真实掩码计算（`/16`、`/25` 等非 `/24` 网段不再误判归属，静态 IP 绑定校验与入站连接统计同步修正）；日志过滤与备份/恢复工作目录改用 `mktemp`，不再使用可预测的 `/tmp` 固定名。
- **回归基线入仓**：新增 `tests/`——`shell-unit.sh`（后端校验器 30+ 用例）、`regress-dns.lua`（页签/单按钮/rmempty 13 项）、`smoke-render.lua`（视图无头渲染）、`run.sh`（一键串跑）。全部只读：不写 UCI、不 reload 防火墙，可在生产路由器直接跑。

### v1.9.4 (2026-12-01)
- **修复页签栏左侧多出一排空白灰框**：v1.9.3 补载 `ui.js` 后，LuCI 的 `L.ui.tabs.init()` 会扫描页面所有 `[data-tab]` 元素当作 CBI 页签面板；页签按钮当时用了 `data-tab`，于是被自动生成一条 `ul.cbi-tabmenu`（5 个 `li`，标题取 `data-tab-title` 为空 → 5 个空白灰块）。改用 `data-pane`（与 IP过滤页一致）后不再被 ui.js 接管。真机无头渲染 + ui.tabs 逻辑复现：旧版生成 1 条 5 项空菜单，新版 0 条。
- **真正只留一个应用入口**：删除 DoH 节内独立「应用设置」按钮（它只提交 dnssettings + doh_apply，是总「应用配置」的子集），相关文案改为指向页面右上方「应用配置」；全页仅页签栏一个总应用按钮。
- **修复「导入备份」形同空转**：导入生成 `netmanager-imported-*.tar.gz`，但 `backup_list` 只列 `netmanager-full-*`、`backup_restore`/`backup_delete` 白名单也不含 imported，导致导入后既看不到也恢复/删不掉。三处统一白名单，列表区分「导入」徽标；导入补成员路径预检与同秒防覆盖。
- **备份批量清理不再误删导入包**：`backup_prune` 原用 `netmanager-*` 通配，会把导入包一并删除；改为只清自建备份，并校验保留数为非负整数。
- **性能与健壮性**：运行时 DNS 面板的 4 次 `uci get` + 1 次 `cat` 合并为单次 shell 调用（每次渲染少起 4 个进程）；默认值补齐后 `reload` 本 Map cursor，避免首装/升级首屏读到旧快照；补齐值加安全字符集校验，防止 `network` 现值含引号时拼进 shell 被截断。
- **版本号不再写死**：`tools/bump_version.py` 同步 `istore/app-meta/Makefile` 的 `PKG_VERSION`（此前长期停在 1.8.14）。
- **真机实测**：导入→列表可见→恢复→删除闭环通过；`backup_prune` 保留导入包；非法文件名/路径穿越被拒；CBI 冒烟展示项与按钮 nil 提交 `uci delete` 调用 0 次；页签模板渲染 5 个 `data-pane`、0 个 `data-tab`；恢复后 DoH/黑白名单/nft/cron/解析全部正常。

### v1.9.3 (2026-12-01)
- **修复 WAN 页签输入框/下拉变空高框、依赖隐藏失效**：真机查实 iStoreOS 25.12 的 istorenas 主题模板全程不引入 `ui.js`（`cbi.js` 仅 argon 主题引入），而 Lua CBI 的 Value/ListValue 渲染为 `data-ui-widget` 占位 div，靠 `cbi_init()` 调 `L.ui` 生成真实控件；缺 ui.js 时 widget 循环抛错、其后的依赖隐藏（`cbi_d_update`）也不再执行——属固件级缺陷，本机所有 Lua CBI 页受影响。新增视图 `netmanager/cbi_ui_fix.htm` 在 body 内同步补载 ui.js（缺 cbi.js 时一并补），上网设置页与静态 IP 页均注入；修复后控件正常渲染、PPPoE 账号/密码随上网方式依赖隐藏。
- **只保留一个「应用配置」按钮**：页签栏常驻按钮与「操作与状态」节内按钮能力完全相同（同触发 `actions._apply` 的 write），节内按钮隐藏渲染（保留 option 供常驻 submit 键触发），全页仅页签栏一个总应用按钮。
- **卸载/备份完整性修复**：① 备份与恢复的状态列表补 `whitelist_v4/v6.list`（原先跨机恢复丢白名单）；② 恢复后补 `network reload` 与 DoH 收敛（`cmd_doh_apply`），原先恢复 WAN 方式/自定义 DNS 不生效、DoH 开关不收敛；③ 卸载 full 清理插件生成的 https-dns-proxy 包配置（带 managed 标记），用户自有配置不动；④ `backup_restore`/`backup_delete` 兼容整路径参数；⑤ 同秒连续备份防同名覆盖（追加 PID）。
- **真机实测闭环**：备份成员 5 配置 + 6 列表齐全；同快照恢复逐字节一致；卸载 full 后文件/nft/cron/明文 DNS 无残留；重装后恢复黑名单 6/1 与白名单测试条目原样回位；回归 DoH 双上游 ok、路由器解析 ok、CBI 冒烟 33 选项 0 失败。
