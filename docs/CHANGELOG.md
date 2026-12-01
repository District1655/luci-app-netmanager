# 更新日志（docs/CHANGELOG.md）

> 本文件从 `README.md` 迁出（2026-11-26），现在**只保留最近 3 个版本**；更早的版本自动归档到 [`docs/CHANGELOG-archive.md`](CHANGELOG-archive.md)。
> `build.yml` 从这里提取当前版本段落作为 GitHub Release body（Release 页只放更新说明，不再堆功能清单/安装方法），段落标题格式必须保持 `### vX.Y.Z (日期)`。
> **忘写不影响发版**：CI 会用 `tools/ensure_changelog.py` 按提交记录自动补一节（已存在则不改动，人工写的优先）；补完后再用 `tools/trim_changelog.py` 裁到 3 版。
> `README.md` 只保留「最近三版要点 + 指向本文件的链接」。

> **2026-11-26 工程更新（版本号不变，交付形态与 CI 变更）**：新增 ipk/apk 双格式打包（`tools/`）、iStore 软件中心上架元数据（`istore/app-meta/`）、Release 后自动构建并提 PR 到 `istoreos/istore-repo` 与 `istoreos/openwrt-app-meta` 的流水线（`.github/workflows/publish-istore.yml`）；README 安装章节按 apk/opkg 双体系重写。

### v1.9.0 (2026-12-01)
- **新增「WAN 侧加密 DNS（DoH）」可选能力**：上网设置页新增开关，开启后路由器自身 DNS 查询走阿里+腾讯 DoH 双加密上游（IPv4/IPv6 解析均加密），不开启不安装任何额外依赖（开启时按需 `apk add https-dns-proxy`）。dnsmasq 上游切换/备份/还原复用包 init 原生机制，插件只管配置与开关。
- **全挂自动回退**：看门狗每 5 分钟直连探测两家 DoH 上游（免疫缓存），全挂自动 stop 服务回退明文 DNS 并醒目告警，恢复后自动切回；可选「严格模式」关闭回退（宁断不漏）。
- **53 劫持可选（默认关）**：映射包 force_dns，防内网设备硬编码 DNS 绕过；页面明示风险——开启后指向内网其它 DNS（如 AdGuard）的 53 查询也会被拉回路由器，内网有自建 DNS 勿开。
- **与现有 DNS 链路互不覆盖**：`dnssettings-apply.sh` 加守卫，DoH 生效时跳过明文转发写入；回退态/关闭时照常。卸载自动还原明文并清看门狗 cron。
- **CLI**：`netmanager doh_status | doh_enable | doh_disable | doh_apply | doh_test | doh_watch`；页面带状态灯与「测试 DoH 上游」按钮。真机验证：开启/回退/恢复/守卫/关闭全链路通过。

### v1.8.27 (2026-12-01)
- **修复插件在线更新必失败（下载的文件不是有效的 tar.gz 包）**：`update_check` 原来固定取 Release 的 `assets[0]`，v1.8.24 起 iStore 发布流水线往 Release 追加了 apk/ipk 资产且 apk 排在第一个，于是下载回来的是 `.apk`，过不了 `update_apply` 的 tar.gz 校验。改为按资产名精确挑选 `luci-app-netmanager-install_vX.Y.Z.tar.gz`（jsonfilter 过滤表达式，真机验证），旧版 jsonfilter 不支持时走命名规则兜底 URL（同样指向 tar.gz）；sha256 校验地址随之回到 `.tar.gz.sha256`。

### v1.8.26 (2026-12-01)
- **修复「IP过滤」页所有操作都弹「添加失败 / 删除失败: Cannot set properties of null (setting 'innerHTML')」**：v1.8.19 把黑名单 / 白名单 / 中国IP限制从设置页搬进新页面 `ip_filter.htm` 时，漏了带回显容器 `<div id="action_result">`，而页面里 17 处操作成功后都往它写结果——于是后端其实已经执行成功（真机核对：点 × 删除后条目已从 `blacklist_v4.list` 和 nft 集合里消失），前端却在渲染回显时抛错，被 `.catch` 当成失败弹窗，列表也停在旧状态不刷新。修复：页面底部补上该容器（4 个页签共用），17 处改成容错的 `showResult()`，容器缺失也不会把一次成功的操作报成失败。
