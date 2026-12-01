# tests

设备端回归脚本，用来在**真实路由器**上验证改动，不写 UCI 配置、不 reload 防火墙，可在生产环境直接运行。

## 文件

| 文件 | 作用 |
| --- | --- |
| `run.sh` | 一键入口：语法检查 + 后端单元 + 前端模板回归 |
| `shell-unit.sh` | 后端校验 helper 单元测试（端口/目标/字段/CIDR/LAN 网段/mktemp） |
| `regress-dns.lua` | DNS 页签 + 共享「应用配置」+ rmempty 不误删（13 项） |
| `smoke-render.lua` | settings/dns 视图无头渲染冒烟（页面能渲染出内容、关键字段在位） |

## 用法

```sh
# 在路由器上（用已安装的插件）
sh tests/run.sh

# 发布前预检：先把待发布的脚本传到 /tmp 再测
sh tests/run.sh /tmp/netmanager
```

单跑某一项：

```sh
sh tests/shell-unit.sh /usr/sbin/netmanager
lua tests/regress-dns.lua
lua tests/smoke-render.lua
```

## 约定

- 退出码 0 = 全部通过；非 0 = 有失败项（输出里 `FAIL xxx`）。
- 输出末行固定为 `RESULT=ALL_PASS` 或 `RESULT=HAS_FAIL`，便于脚本/CI 判断。
- Lua 两项依赖 `luci.*` 模块，必须在装有 LuCI 的设备上跑；纯 shell 环境会 SKIP 而不是判失败。
- 不要把这些脚本改成"会写配置"的形式：它们的存在意义是**只读验证**，避免验证本身制造事故。

## 对应版本

- `regress-dns.lua`、`smoke-render.lua`：v1.9.2 页面修复的回归基线
- `shell-unit.sh`：v1.9.5 输入校验/防误覆盖改造的回归基线
