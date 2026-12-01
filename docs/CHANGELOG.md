# 更新日志（docs/CHANGELOG.md）

> 本文件从 `README.md` 迁出（2026-11-26），现在**只保留最近 3 个版本**；更早的版本自动归档到 [`docs/CHANGELOG-archive.md`](CHANGELOG-archive.md)。
> `build.yml` 从这里提取当前版本段落作为 GitHub Release body（Release 页只放更新说明，不再堆功能清单/安装方法），段落标题格式必须保持 `### vX.Y.Z (日期)`。
> **忘写不影响发版**：CI 会用 `tools/ensure_changelog.py` 按提交记录自动补一节（已存在则不改动，人工写的优先）；补完后再用 `tools/trim_changelog.py` 裁到 3 版。
> `README.md` 只保留「最近三版要点 + 指向本文件的链接」。

> **2026-11-26 工程更新（版本号不变，交付形态与 CI 变更）**：新增 ipk/apk 双格式打包（`tools/`）、iStore 软件中心上架元数据（`istore/app-meta/`）、Release 后自动构建并提 PR 到 `istoreos/istore-repo` 与 `istoreos/openwrt-app-meta` 的流水线（`.github/workflows/publish-istore.yml`）；README 安装章节按 apk/opkg 双体系重写。

### v1.9.3 (2026-12-01)
- **修复 WAN 页签输入框/下拉变空高框、依赖隐藏失效**：真机查实 iStoreOS 25.12 的 istorenas 主题模板全程不引入 `ui.js`（`cbi.js` 仅 argon 主题引入），而 Lua CBI 的 Value/ListValue 渲染为 `data-ui-widget` 占位 div，靠 `cbi_init()` 调 `L.ui` 生成真实控件；缺 ui.js 时 widget 循环抛错、其后的依赖隐藏（`cbi_d_update`）也不再执行——属固件级缺陷，本机所有 Lua CBI 页受影响。新增视图 `netmanager/cbi_ui_fix.htm` 在 body 内同步补载 ui.js（缺 cbi.js 时一并补），上网设置页与静态 IP 页均注入；修复后控件正常渲染、PPPoE 账号/密码随上网方式依赖隐藏。
- **只保留一个「应用配置」按钮**：页签栏常驻按钮与「操作与状态」节内按钮能力完全相同（同触发 `actions._apply` 的 write），节内按钮隐藏渲染（保留 option 供常驻 submit 键触发），全页仅页签栏一个总应用按钮。
- **卸载/备份完整性修复**：① 备份与恢复的状态列表补 `whitelist_v4/v6.list`（原先跨机恢复丢白名单）；② 恢复后补 `network reload` 与 DoH 收敛（`cmd_doh_apply`），原先恢复 WAN 方式/自定义 DNS 不生效、DoH 开关不收敛；③ 卸载 full 清理插件生成的 https-dns-proxy 包配置（带 managed 标记），用户自有配置不动；④ `backup_restore`/`backup_delete` 兼容整路径参数；⑤ 同秒连续备份防同名覆盖（追加 PID）。
- **真机实测闭环**：备份成员 5 配置 + 6 列表齐全；同快照恢复逐字节一致；卸载 full 后文件/nft/cron/明文 DNS 无残留；重装后恢复黑名单 6/1 与白名单测试条目原样回位；回归 DoH 双上游 ok、路由器解析 ok、CBI 冒烟 33 选项 0 失败。

### v1.9.2 (2026-12-01)
- **修复点「测试上游 / 应用设置 / 应用配置」必弹「某些设置未能保存：共有 3 项设置无法保存：没有可删除的相关项目」**：LuCI CBI 的 AbstractValue 默认 `rmempty=true`，提交时会对「无表单值」的选项执行 uci delete；状态灯 DummyValue 与三个按钮选项从不存 UCI，未点击的按钮+状态灯恰好 3 项每次提交都 delete 失败被记成保存错误。给这 4 个展示/按钮选项显式 `rmempty=false` 后不再触发 delete（真机 parse 模拟：4 选项 nil 提交 del 调用 0 次）。
- **上网设置页改卡片式页签**（对齐 IP过滤页观感）：WAN 上网 / LAN 与 IPv6 / DNS 转发 / 加密 DNS（DoH）/ 操作与状态 五页签，localStorage 记忆；CBI 四个 Map 本就共用一个 form，页签只做视觉分组、隐藏页签输入仍随表单提交；页签栏右侧常驻「应用配置」按钮任意页签可一键应用；有校验错误时自动跳到含错误页签。页面过长问题消除。
- **验证**：CBI 冒烟 33 选项 0 失败；页签模板无头渲染通过、内联 JS node 语法检查通过；DoH 功能链路不受影响。

### v1.9.1 (2026-12-01)
- **DoH 上游可自定义**：上网设置页「WAN 侧加密 DNS」节新增「DoH 上游地址」多行输入（UCI list `dnssettings.doh.upstream`），默认阿里+腾讯，可增删自定义地址；校验 https:// 前缀、禁空格/引号、去重、至少保留一条。每条地址对应一个 https-dns-proxy 实例（127.0.0.1:5053 起递增），dnsmasq 自动跟随；老版本升级自动补默认列表。
- **通用上游探测**：健康探测改 RFC8484 wireformat POST 直连（标准 DoH 均支持，免疫缓存），失败再退 JSON 接口兜底；`doh_test` 一键输出全部已配置上游逐条 ok/fail + 路由器解析结果，看门狗按「全部上游挂」判定回退，不再写死两家。
- **按钮语义修正**：「测试上游」按钮一键完成全部测试（普通样式）；原蓝色「测试 DoH 上游」按钮改为「应用设置」，点击即提交本节 UCI 并收敛 DoH 开关/上游/劫持/严格模式；状态灯显示上游条数。页面文案、README、方案文档同步更新。
- **真机验证**：默认/自定义（360 通过、cloudflare 境内按预期失败）逐条探测、4 实例端口递增与删减收敛、全挂回退/恢复、CBI 冒烟 33 选项 0 失败、上游校验 5 用例、两按钮 write 实跑、关闭无残留、黑名单完好，全链路通过。
