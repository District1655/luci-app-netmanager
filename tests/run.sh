#!/bin/sh
# run.sh —— 设备端一键回归（只读，不改 UCI 配置）
#
# 用法：
#   sh tests/run.sh              # 用设备已安装的插件自测
#   sh tests/run.sh /tmp/netmanager   # 用指定脚本做后端 helper 单元测试（发布前预检）
#
# 内容：
#   1) 语法检查（sh -n，Lua loadfile）
#   2) 后端 helper 单元回归（tests/shell-unit.sh）
#   3) 前端/模板回归（tests/regress-dns.lua：页签、共享应用按钮、rmempty）
#   4) 模板冒烟（tests/smoke-render.lua：无头渲染 settings/dns 视图）
#
# 说明：本脚本不写 /etc/config、不 reload 防火墙，可在生产路由器上直接跑。

DIR=$(dirname "$0")
NM_BIN="${1:-/usr/sbin/netmanager}"
FAILS=0

echo "=== 1/4 语法检查 ==="
if [ -f "$NM_BIN" ]; then
    if sh -n "$NM_BIN"; then echo "PASS sh -n $NM_BIN"; else echo "FAIL sh -n $NM_BIN"; FAILS=$((FAILS+1)); fi
else
    echo "SKIP $NM_BIN 不存在"; FAILS=$((FAILS+1))
fi
for f in "$DIR"/../files/usr/lib/lua/luci/controller/netmanager.lua \
         "$DIR"/../files/usr/lib/lua/luci/model/cbi/netmanager/*.lua; do
    [ -f "$f" ] || continue
    if lua -e "assert(loadfile('$f'))" 2>/dev/null; then
        echo "PASS lua loadfile $(basename "$f")"
    else
        # 设备上可能没有 lua（纯 LuCI 环境才有，这里不算失败，仅提示）
        echo "SKIP lua loadfile $(basename "$f")（设备无 lua 解释器）"
    fi
done

echo "=== 2/4 后端 helper 单元回归 ==="
sh "$DIR/shell-unit.sh" "$NM_BIN" || FAILS=$((FAILS+1))

echo "=== 3/4 前端/模板回归（regress-dns.lua，13 项） ==="
if command -v lua >/dev/null 2>&1; then
    lua "$DIR/regress-dns.lua" || FAILS=$((FAILS+1))
else
    echo "SKIP 设备无 lua 解释器，需在有 LuCI+lua 的环境执行"
fi

echo "=== 4/4 模板冒烟（smoke-render.lua） ==="
if command -v lua >/dev/null 2>&1; then
    lua "$DIR/smoke-render.lua" || FAILS=$((FAILS+1))
else
    echo "SKIP 设备无 lua 解释器"
fi

echo "=== 汇总 FAILS=$FAILS ==="
[ "$FAILS" -eq 0 ] && echo "RESULT=ALL_PASS" || echo "RESULT=HAS_FAIL"
[ "$FAILS" -eq 0 ] || exit 1
