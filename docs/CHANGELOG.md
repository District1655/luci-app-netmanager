# 更新日志（docs/CHANGELOG.md）

> 本文件从 `README.md` 迁出（2026-11-26），现在**只保留最近 3 个版本**；更早的版本自动归档到 [`docs/CHANGELOG-archive.md`](CHANGELOG-archive.md)。
> `build.yml` 从这里提取当前版本段落作为 GitHub Release body（Release 页只放更新说明，不再堆功能清单/安装方法），段落标题格式必须保持 `### vX.Y.Z (日期)`。
> **忘写不影响发版**：CI 会用 `tools/ensure_changelog.py` 按提交记录自动补一节（已存在则不改动，人工写的优先）；补完后再用 `tools/trim_changelog.py` 裁到 3 版。
> `README.md` 只保留「最近三版要点 + 指向本文件的链接」。

> **2026-11-26 工程更新（版本号不变，交付形态与 CI 变更）**：新增 ipk/apk 双格式打包（`tools/`）、iStore 软件中心上架元数据（`istore/app-meta/`）、Release 后自动构建并提 PR 到 `istoreos/istore-repo` 与 `istoreos/openwrt-app-meta` 的流水线（`.github/workflows/publish-istore.yml`）；README 安装章节按 apk/opkg 双体系重写。

### v1.9.11 (2026-12-19)

> 主题：界面预览统一为一张完整功能页 GIF 动图，并修复 SSH 登录日志失败排行榜 IP 列不显示的问题。

- **界面预览改为单张 GIF**：重新生成 `docs/images/netmanager-demo.gif`，完整演示系统概览、端口转发、规则管理、SSH 登录日志、端口访问日志、IP 过滤与设置页；全部使用示例数据（198.51.100.x / 2001:db8::/32 与示例 MAC），README 与 iStore PR 正文统一引用该动图，移除两张静态预览 PNG。
- **修复 SSH 失败排行榜 IP 列为空**：后端 `---STATS---` 输出格式为 `IP|次数`，前端此前统一按 `parts[2]` 取 IP 导致排行表格 IP 显示空白；现按分节分别解析，成功/失败记录取 `parts[2]`，排行榜取 `parts[0]` 作为 IP、`parts[1]` 作为次数。
- **验证**：离线渲染各功能页并生成 GIF；路由器端同步更新后核对核心文件 md5 一致。

### v1.9.10 (2026-12-19)

> 主题：调整端口转发页「立即同步」按钮位置，与「IPv6 端口映射 (DNAT)」标题同行右对齐，说明文字独占整行更清晰。

- **按钮布局**：将「立即同步」从说明文字末尾移到 IPv6 端口映射标题行右侧，标题与按钮左右对齐，窄屏/宽屏都保持一行；下方说明文字不再被按钮打断。
- **文档/预览**：同步更新端口转发界面预览图（`docs/images/preview-port-forward.png`）。

### v1.9.9 (2026-12-19)

> 主题：系统概览按接口重新整合（WAN/LAN/物理网口），补齐命中数自动刷新与精准统计，修复 SSH 失败排行榜解析，并更新界面预览图。

- **系统概览按接口分类**：顶部状态卡片保留，下面拆成 WAN 接口 / LAN 接口两张卡片（上网方式、逻辑接口、物理网口、MAC、IPv4/IPv6、网关、IPv6 出口与默认路由、PD 前缀、WAN 上游与 LAN 下发双栈 DNS）；新增物理网口表（网口名 / 角色 WAN·LAN·未使用 / 链路状态 / 速率 / MAC）与系统信息区（运行时间、负载、默认转发目标）；桌面端双列、窄屏自动堆叠。
- **端口转发命中数与排版修复**：表格强制单行不折行（宽屏自适应、窄屏横向滚动），操作按钮不再被挤成两行；后端命中数改为按 fw4 规则名（`comment "!fw4: <name>"`）精确统计，兼容端口范围、TCP+UDP、IPv6 DNAT 与 IPv6 直连放行规则，并排除 `(reflection)` 反射规则；列表与命中数每 5 秒自动刷新（页面隐藏时暂停）。
- **修复 SSH 登录日志失败排行榜**：dropbear 日志实际为 `from <IP:port>`，旧解析只认 `from IP:port` 导致排行统计恒为空；统一兼容 `from IP:port`、`from <IP:port>` 与 IPv6，过滤 `Exit before auth ... 0 fails` 正常探测/断开噪声，只统计 `Bad password attempt` / `Bad login attempt` / `invalid user` 等真实认证失败，并修复无效用户识别。
- **文档与预览**：README 界面预览更新为新版系统概览与端口转发示例图（`docs/images/preview-overview.png`、`preview-port-forward.png`），示例数据均为文档专用地址段；功能说明与最近更新日志同步。
- **验证**：路由器 `tests/shell-unit.sh` **70/70 全部通过**；模拟 dropbear 日志验证失败列表与 Top 10 排行输出正确；端口列表按规则名取计数器与实际 nft 计数一致；离线渲染预览图与真实视图模板一致；最终仓库文件与路由器部署文件 md5 一致。
