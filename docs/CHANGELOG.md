# 更新日志（docs/CHANGELOG.md）

> 本文件从 `README.md` 迁出（2026-11-26），现在**只保留最近 3 个版本**；更早的版本自动归档到 [`docs/CHANGELOG-archive.md`](CHANGELOG-archive.md)。
> `build.yml` 从这里提取当前版本段落作为 GitHub Release body（Release 页只放更新说明，不再堆功能清单/安装方法），段落标题格式必须保持 `### vX.Y.Z (日期)`。
> **忘写不影响发版**：CI 会用 `tools/ensure_changelog.py` 按提交记录自动补一节（已存在则不改动，人工写的优先）；补完后再用 `tools/trim_changelog.py` 裁到 3 版。
> `README.md` 只保留「最近三版要点 + 指向本文件的链接」。

> **2026-11-26 工程更新（版本号不变，交付形态与 CI 变更）**：新增 ipk/apk 双格式打包（`tools/`）、iStore 软件中心上架元数据（`istore/app-meta/`）、Release 后自动构建并提 PR 到 `istoreos/istore-repo` 与 `istoreos/openwrt-app-meta` 的流水线（`.github/workflows/publish-istore.yml`）；README 安装章节按 apk/opkg 双体系重写。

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

### v1.9.2 (2026-12-01)
- **修复点「测试上游 / 应用设置 / 应用配置」必弹「某些设置未能保存：共有 3 项设置无法保存：没有可删除的相关项目」**：LuCI CBI 的 AbstractValue 默认 `rmempty=true`，提交时会对「无表单值」的选项执行 uci delete；状态灯 DummyValue 与三个按钮选项从不存 UCI，未点击的按钮+状态灯恰好 3 项每次提交都 delete 失败被记成保存错误。给这 4 个展示/按钮选项显式 `rmempty=false` 后不再触发 delete（真机 parse 模拟：4 选项 nil 提交 del 调用 0 次）。
- **上网设置页改卡片式页签**（对齐 IP过滤页观感）：WAN 上网 / LAN 与 IPv6 / DNS 转发 / 加密 DNS（DoH）/ 操作与状态 五页签，localStorage 记忆；CBI 四个 Map 本就共用一个 form，页签只做视觉分组、隐藏页签输入仍随表单提交；页签栏右侧常驻「应用配置」按钮任意页签可一键应用；有校验错误时自动跳到含错误页签。页面过长问题消除。
- **验证**：CBI 冒烟 33 选项 0 失败；页签模板无头渲染通过、内联 JS node 语法检查通过；DoH 功能链路不受影响。
