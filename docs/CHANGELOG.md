# 更新日志（docs/CHANGELOG.md）

> 本文件从 `README.md` 迁出（2026-11-26），现在**只保留最近 3 个版本**；更早的版本自动归档到 [`docs/CHANGELOG-archive.md`](CHANGELOG-archive.md)。
> `build.yml` 从这里提取当前版本段落作为 GitHub Release body（Release 页只放更新说明，不再堆功能清单/安装方法），段落标题格式必须保持 `### vX.Y.Z (日期)`。
> **忘写不影响发版**：CI 会用 `tools/ensure_changelog.py` 按提交记录自动补一节（已存在则不改动，人工写的优先）；补完后再用 `tools/trim_changelog.py` 裁到 3 版。
> `README.md` 只保留「最近三版要点 + 指向本文件的链接」。

> **2026-11-26 工程更新（版本号不变，交付形态与 CI 变更）**：新增 ipk/apk 双格式打包（`tools/`）、iStore 软件中心上架元数据（`istore/app-meta/`）、Release 后自动构建并提 PR 到 `istoreos/istore-repo` 与 `istoreos/openwrt-app-meta` 的流水线（`.github/workflows/publish-istore.yml`）；README 安装章节按 apk/opkg 双体系重写。

### v1.9.2 (2026-12-01)
- **修复点「测试上游 / 应用设置 / 应用配置」必弹「某些设置未能保存：共有 3 项设置无法保存：没有可删除的相关项目」**：LuCI CBI 的 AbstractValue 默认 `rmempty=true`，提交时会对「无表单值」的选项执行 uci delete；状态灯 DummyValue 与三个按钮选项从不存 UCI，未点击的按钮+状态灯恰好 3 项每次提交都 delete 失败被记成保存错误。给这 4 个展示/按钮选项显式 `rmempty=false` 后不再触发 delete（真机 parse 模拟：4 选项 nil 提交 del 调用 0 次）。
- **上网设置页改卡片式页签**（对齐 IP过滤页观感）：WAN 上网 / LAN 与 IPv6 / DNS 转发 / 加密 DNS（DoH）/ 操作与状态 五页签，localStorage 记忆；CBI 四个 Map 本就共用一个 form，页签只做视觉分组、隐藏页签输入仍随表单提交；页签栏右侧常驻「应用配置」按钮任意页签可一键应用；有校验错误时自动跳到含错误页签。页面过长问题消除。
- **验证**：CBI 冒烟 33 选项 0 失败；页签模板无头渲染通过、内联 JS node 语法检查通过；DoH 功能链路不受影响。

### v1.9.1 (2026-12-01)
- **DoH 上游可自定义**：上网设置页「WAN 侧加密 DNS」节新增「DoH 上游地址」多行输入（UCI list `dnssettings.doh.upstream`），默认阿里+腾讯，可增删自定义地址；校验 https:// 前缀、禁空格/引号、去重、至少保留一条。每条地址对应一个 https-dns-proxy 实例（127.0.0.1:5053 起递增），dnsmasq 自动跟随；老版本升级自动补默认列表。
- **通用上游探测**：健康探测改 RFC8484 wireformat POST 直连（标准 DoH 均支持，免疫缓存），失败再退 JSON 接口兜底；`doh_test` 一键输出全部已配置上游逐条 ok/fail + 路由器解析结果，看门狗按「全部上游挂」判定回退，不再写死两家。
- **按钮语义修正**：「测试上游」按钮一键完成全部测试（普通样式）；原蓝色「测试 DoH 上游」按钮改为「应用设置」，点击即提交本节 UCI 并收敛 DoH 开关/上游/劫持/严格模式；状态灯显示上游条数。页面文案、README、方案文档同步更新。
- **真机验证**：默认/自定义（360 通过、cloudflare 境内按预期失败）逐条探测、4 实例端口递增与删减收敛、全挂回退/恢复、CBI 冒烟 33 选项 0 失败、上游校验 5 用例、两按钮 write 实跑、关闭无残留、黑名单完好，全链路通过。

### v1.9.0 (2026-12-01)
- **新增「WAN 侧加密 DNS（DoH）」可选能力**：上网设置页新增开关，开启后路由器自身 DNS 查询走阿里+腾讯 DoH 双加密上游（IPv4/IPv6 解析均加密），不开启不安装任何额外依赖（开启时按需 `apk add https-dns-proxy`）。dnsmasq 上游切换/备份/还原复用包 init 原生机制，插件只管配置与开关。
- **全挂自动回退**：看门狗每 5 分钟直连探测两家 DoH 上游（免疫缓存），全挂自动 stop 服务回退明文 DNS 并醒目告警，恢复后自动切回；可选「严格模式」关闭回退（宁断不漏）。
- **53 劫持可选（默认关）**：映射包 force_dns，防内网设备硬编码 DNS 绕过；页面明示风险——开启后指向内网其它 DNS（如 AdGuard）的 53 查询也会被拉回路由器，内网有自建 DNS 勿开。
- **与现有 DNS 链路互不覆盖**：`dnssettings-apply.sh` 加守卫，DoH 生效时跳过明文转发写入；回退态/关闭时照常。卸载自动还原明文并清看门狗 cron。
- **CLI**：`netmanager doh_status | doh_enable | doh_disable | doh_apply | doh_test | doh_watch`；页面带状态灯与「测试 DoH 上游」按钮。真机验证：开启/回退/恢复/守卫/关闭全链路通过。
