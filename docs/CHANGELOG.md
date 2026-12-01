# 更新日志（docs/CHANGELOG.md）

> 本文件从 `README.md` 迁出（2026-11-26），现在**只保留最近 3 个版本**；更早的版本自动归档到 [`docs/CHANGELOG-archive.md`](CHANGELOG-archive.md)。
> `build.yml` 从这里提取当前版本段落作为 GitHub Release body（Release 页只放更新说明，不再堆功能清单/安装方法），段落标题格式必须保持 `### vX.Y.Z (日期)`。
> **忘写不影响发版**：CI 会用 `tools/ensure_changelog.py` 按提交记录自动补一节（已存在则不改动，人工写的优先）；补完后再用 `tools/trim_changelog.py` 裁到 3 版。
> `README.md` 只保留「最近三版要点 + 指向本文件的链接」。

> **2026-11-26 工程更新（版本号不变，交付形态与 CI 变更）**：新增 ipk/apk 双格式打包（`tools/`）、iStore 软件中心上架元数据（`istore/app-meta/`）、Release 后自动构建并提 PR 到 `istoreos/istore-repo` 与 `istoreos/openwrt-app-meta` 的流水线（`.github/workflows/publish-istore.yml`）；README 安装章节按 apk/opkg 双体系重写。

### v1.8.26 (2026-12-01)
- **修复「IP过滤」页所有操作都弹「添加失败 / 删除失败: Cannot set properties of null (setting 'innerHTML')」**：v1.8.19 把黑名单 / 白名单 / 中国IP限制从设置页搬进新页面 `ip_filter.htm` 时，漏了带回显容器 `<div id="action_result">`，而页面里 17 处操作成功后都往它写结果——于是后端其实已经执行成功（真机核对：点 × 删除后条目已从 `blacklist_v4.list` 和 nft 集合里消失），前端却在渲染回显时抛错，被 `.catch` 当成失败弹窗，列表也停在旧状态不刷新。修复：页面底部补上该容器（4 个页签共用），17 处改成容错的 `showResult()`，容器缺失也不会把一次成功的操作报成失败。

### v1.8.25 (2026-11-30)
- **Release 页只放本次更新说明**：`build.yml` 的 Release body 精简成「版本号 + 当前版本更新日志」，去掉功能清单、安装方法、命令行用法等长文，同时关掉 GitHub 自动生成的 `generate_release_notes`（不再混入 Contributors 列表）。以后 Releases 页面逐版清清爽爽，长文档统一回 README 看。
- **更新日志固定保留最近 3 版**：新增 `tools/trim_changelog.py`，`docs/CHANGELOG.md` 超过 3 版的历史段落自动挪到 `docs/CHANGELOG-archive.md`（按版本倒序、按标题去重、可重复执行，不会丢历史）。
- **全流程自动化**：CI 补完日志后会自动裁剪、有变化就提交（`[skip ci]`）；`tools/bump_version.py` 升版时也会顺手裁剪，发版只需「bump + 写一段日志 + push」。

### v1.8.24 (2026-11-30)
- **修复 25.12 上打开「静态IP分配」/「上网设置」报 `module 'uci' not found`（issue #4）**：25.12 起 LuCI 默认镜像不带 Lua 运行时，装了 `luci-compat` 后 controller 能注册，但 CBI 模型里 `require "uci"` 依赖的是 Lua 的 uci 绑定，而 `luci-compat` / `luci-lua-runtime` 并不带它——于是打开任何 CBI 页都会在 `ucodebridge.lua` 抛 `module 'uci' not found`。修复方式是把 `libuci-lua` 写进包依赖：`.apk`（`tools/build_apk.sh`）与 `.ipk`（`tools/build_ipk.py`）的 Depends 都补上，`apk`/`opkg` 安装时自动从源里拉。用 `.tar.gz` 脚本手装的，需先手动 `apk add libuci-lua`。
- **README 补「运行依赖」说明**：明确 25.12+ 需要 `luci-compat` + `libuci-lua`，并区分「包装自动补齐」与「脚本手装需自备」。
