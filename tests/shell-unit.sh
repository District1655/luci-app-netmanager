#!/bin/sh
# shell-unit.sh —— 后端校验 helper 的单元回归（只读，不改任何 UCI 配置）
#
# 用法（在已安装本插件的设备上）：
#   sh tests/shell-unit.sh                  # 测设备上已安装的 /usr/sbin/netmanager
#   sh tests/shell-unit.sh /tmp/netmanager  # 测指定文件（如待发布的脚本）
#
# 覆盖：端口规格/端口列表/转发目标/防火墙字段/CIDR 纯化(IPv4+IPv6)/LAN 网段判断/安全临时文件
# 退出码：0 = 全部通过，1 = 有失败

NM_BIN="${1:-/usr/sbin/netmanager}"
if [ ! -f "$NM_BIN" ]; then
    echo "SKIP 找不到 $NM_BIN"
    exit 1
fi

# 以 help 作为唯一参数 source，避免触发任何真实动作（只会打印 usage）
set -- help
. "$NM_BIN" >/dev/null 2>&1

fails=0
total=0
ok()   { total=$((total+1)); echo "PASS $1"; }
ng()   { total=$((total+1)); fails=$((fails+1)); echo "FAIL $1"; }
# expect <期望 0=接受/1=拒绝> <说明> <命令...>
expect() {
    local want="$1" label="$2"; shift 2
    if [ "$want" = "0" ]; then
        "$@" >/dev/null 2>&1 && ok "$label" || ng "$label"
    else
        "$@" >/dev/null 2>&1 && ng "$label" || ok "$label"
    fi
}

echo "== nm_valid_port_spec =="
expect 0 "单端口 80"            nm_valid_port_spec 80
expect 0 "端口段 51115-51117"   nm_valid_port_spec 51115-51117
expect 0 "边界 65535"           nm_valid_port_spec 65535
expect 1 "拒绝 0"               nm_valid_port_spec 0
expect 1 "拒绝 65536"           nm_valid_port_spec 65536
expect 1 "拒绝倒序段"           nm_valid_port_spec 51117-51115
expect 1 "拒绝多重横线"         nm_valid_port_spec '*-*-*'
expect 1 "拒绝空格串"           nm_valid_port_spec '80 81'

echo "== nm_port_plan (v1.9.7 范围端口按顺序一一对应) =="
plan=$(nm_port_plan 666 555)
[ "$plan" = "single 666 555" ] && ok "单端口翻译 666→555" || ng "单端口翻译 输出=$plan"
plan=$(nm_port_plan 51115-51117 51115-51117)
[ "$plan" = "identity 51115-51117" ] && ok "同范围映射保留原端口（不写 dest_port）" || ng "同范围映射 输出=$plan"
plan=$(nm_port_plan 51115-51117 555)
[ "$plan" = "single 51115-51117 555" ] && ok "范围→单端口" || ng "范围→单端口 输出=$plan"
plan=$(nm_port_plan 51115-51117 21115-21117)
want=$(printf 'pair 51115 21115\npair 51116 21116\npair 51117 21117')
[ "$plan" = "$want" ] && ok "等长范围逐端口一一对应 51115-51117→21115-21117" || ng "范围→范围 输出=$plan"
nm_port_plan 555 666-668 >/dev/null 2>&1; [ $? -eq 1 ] && ok "拒绝 单端口→内部范围" || ng "单端口→内部范围 应返回 1"
nm_port_plan 51115-51117 21115-21118 >/dev/null 2>&1; [ $? -eq 2 ] && ok "拒绝 范围长度不一致" || ng "范围长度不一致 应返回 2"
plan=$(nm_port_plan 1-9 1-9)
[ "$plan" = "identity 1-9" ] && ok "同大小范围 1-9→1-9 允许" || ng "1-9→1-9 输出=$plan"
plan=$(nm_port_plan 1-9 5)
[ "$plan" = "single 1-9 5" ] && ok "大范围→单端口 1-9→5 允许" || ng "1-9→5 输出=$plan"
nm_port_plan 1-9 1-8 >/dev/null 2>&1; [ $? -eq 2 ] && ok "拒绝 1-9→1-8 长度不一致" || ng "1-9→1-8 应返回 2"

echo "== nm_port_spec_covers / nm_proto_overlap (v1.9.8 范围聚合操作) =="
expect 0 "范围覆盖范围内单端口"       nm_port_spec_covers 51116 51115-51117
expect 1 "范围不覆盖范围外端口"       nm_port_spec_covers 51118 51115-51117
expect 0 "精确范围匹配"               nm_port_spec_covers 51115-51117 51115-51117
expect 1 "范围不匹配不同范围"         nm_port_spec_covers 51116-51118 51115-51117
expect 0 "单端口匹配目标单端口"       nm_port_spec_covers 555 555
expect 0 "协议重叠 tcp→tcpudp"        nm_proto_overlap tcp tcpudp
expect 0 "协议重叠 tcpudp→udp"        nm_proto_overlap tcpudp udp
expect 1 "协议不重叠 tcp→udp"         nm_proto_overlap tcp udp
expect 0 "协议重叠 both→tcp"          nm_proto_overlap both tcp

echo "== nm_valid_port_list =="
expect 0 "空值=不限"            nm_valid_port_list ''
expect 0 "通配 *"               nm_valid_port_list '*'
expect 0 "逗号分隔"             nm_valid_port_list '80,443'
expect 0 "空格分隔"             nm_valid_port_list '80 443'
expect 1 "拒绝命令注入"         nm_valid_port_list '80;rm'
expect 1 "拒绝字母"             nm_valid_port_list 'a-b'

echo "== nm_valid_target =="
expect 0 "IPv4 目标"            nm_valid_target 192.168.31.3
expect 0 "IPv6 目标"            nm_valid_target 2001:db8::1
expect 0 "MAC 目标"             nm_valid_target bc:24:11:da:22:a6
expect 1 "拒绝通配 *"           nm_valid_target '*'
expect 1 "拒绝路径"             nm_valid_target 'a/b'
expect 0 "主机名锚点"           nm_valid_target 'host-1'

echo "== rule_field_check =="
expect 0 "ACCEPT/tcp/80/any"    rule_field_check ACCEPT tcp 80 any wan lan
expect 0 "NOTRACK/udp/53"       rule_field_check NOTRACK udp 53 any wan lan
expect 1 "拒绝动作拼写错误"     rule_field_check ACCEP tcp 80 any wan lan
expect 1 "拒绝小写动作"         rule_field_check accept tcp 80 any wan lan
expect 1 "拒绝非法协议"         rule_field_check ACCEPT ftp 80 any wan lan
expect 1 "拒绝非法 IP 版本"     rule_field_check ACCEPT tcp 80 ipv5 wan lan
expect 1 "拒绝非法区域名"       rule_field_check ACCEPT tcp 80 any 'wan;x' lan

echo "== nm_filter_cidr_v4 =="
printf '1.1.1.0/24\r\n999.1.1.1/24\n1.2.3.4/33\n01.2.3.0/24\n10.0.0.0/8\n' > /tmp/nm-test-v4.txt
nm_filter_cidr_v4 /tmp/nm-test-v4.txt /tmp/nm-test-v4.out 2>/dev/null
n=$(grep -c . /tmp/nm-test-v4.out 2>/dev/null)
[ "${n:-0}" = "2" ] && ok "只保留 2 条合法 IPv4 CIDR（过滤超范围/前导零）" || ng "IPv4 CIDR 过滤结果=$n（应为 2）"
grep -q '^10\.0\.0\.0/8$' /tmp/nm-test-v4.out 2>/dev/null && ok "保留 10.0.0.0/8" || ng "丢失 10.0.0.0/8"
grep -q '999' /tmp/nm-test-v4.out 2>/dev/null && ng "坏值 999.1.1.1/24 未被过滤" || ok "坏值未混入"
rm -f /tmp/nm-test-v4.txt /tmp/nm-test-v4.out

echo "== nm_filter_cidr_v6 =="
printf '2001:db8::/32\n2001:db8:zz::/32\n2001:db8::1:2:3:4:5:6:7:8/64\n::1/128\n::1/200\n' > /tmp/nm-test-v6.txt
nm_filter_cidr_v6 /tmp/nm-test-v6.txt /tmp/nm-test-v6.out 2>/dev/null
n=$(grep -c . /tmp/nm-test-v6.out 2>/dev/null)
[ "${n:-0}" = "2" ] && ok "只保留 2 条合法 IPv6 CIDR（过滤非法组/超长前缀）" || ng "IPv6 CIDR 过滤结果=$n（应为 2）"
grep -q '^::1/128$' /tmp/nm-test-v6.out 2>/dev/null && ok "保留 ::1/128" || ng "丢失 ::1/128"
rm -f /tmp/nm-test-v6.txt /tmp/nm-test-v6.out

echo "== nm_ip_in_cidr / nm_lan_cidr =="
expect 0 "/24 内地址"           nm_ip_in_cidr 192.168.31.50 192.168.31.0/24
expect 1 "/24 外地址"           nm_ip_in_cidr 192.168.32.50 192.168.31.0/24
expect 0 "/16 内地址"           nm_ip_in_cidr 10.8.9.7 10.8.0.0/16
expect 0 "/25 内地址"           nm_ip_in_cidr 192.168.31.100 192.168.31.0/25
expect 1 "/25 外地址"           nm_ip_in_cidr 192.168.31.200 192.168.31.0/25
lan=$(nm_lan_cidr 2>/dev/null)
case "$lan" in
    */*) ok "LAN 网段可计算: $lan" ;;
    *)   ng "LAN 网段计算失败" ;;
esac

echo "== nm_mktemp =="
t=$(nm_mktemp)
if [ -n "$t" ] && [ -f "$t" ]; then
    ok "临时文件名不可预测: $t"
    rm -f "$t"
else
    ng "mktemp 失败"
fi

echo "== selfheal_decide (v1.9.6 订阅自愈判定) =="
# 参数: e4 e6 up4 up6 → 期望 "need4 need6"
sd() {
    if [ "$(selfheal_decide "$1" "$2" "$3" "$4")" = "$5" ]; then ok "$6"; else ng "$6"; fi
}
sd 1 1 1 1 "0 0" "开+规则在→不动"
sd 0 0 1 1 "0 0" "关+规则在→不动"
sd 1 1 0 0 "1 1" "开+缺失→重建"
sd 0 0 0 0 "0 0" "关+缺失→绝不重建(保证关得掉)"
sd 0 1 0 0 "0 1" "关v4留v6+缺失→只补v6"
sd 1 0 0 0 "1 0" "留v4关v6+缺失→只补v4"
sd 1 1 0 1 "1 0" "仅v4缺失→只补v4"
sd 1 1 1 0 "0 1" "仅v6缺失→只补v6"
sd "" "" 0 0 "0 0" "开关未设置→按关处理"

echo "== selfheal cron 标记与清理模式兼容 =="
line=$(grep -F 'netmanager china_selfheal >/dev/null' "$NM_BIN" | head -1)
case "$line" in
    *"china_filter update"*) ng "自愈 cron 会被 disable 误删" ;;
    *) ok "disable 不会误删自愈 cron" ;;
esac
case "$line" in
    *"netmanager china_filter"*) ok "uninstall 能清掉自愈 cron" ;;
    *) ng "uninstall 清不掉自愈 cron" ;;
esac

echo "== selfheal uci 节路径（防回归） =="
body=$(awk '/^cmd_china_selfheal\(\)/{f=1} f{print} f&&/^}/{exit}' "$NM_BIN")
case "$body" in
    *netmanager.global*) ng "selfheal 误用 netmanager.global（真实节为 settings）" ;;
    *) ok "selfheal 未误用 global 节" ;;
esac
case "$body" in
    *china_get_enable*china6_get_enable*) ok "selfheal 经 china_get_enable/china6_get_enable 读开关(settings)" ;;
    *) ng "selfheal 未用标准开关读取助手" ;;
esac

echo "TOTAL=$total FAILS=$fails"
[ "$fails" -eq 0 ] && echo "RESULT=ALL_PASS" || echo "RESULT=HAS_FAIL"
[ "$fails" -eq 0 ] || exit 1
