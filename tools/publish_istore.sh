#!/usr/bin/env bash
# 自动把 luci-app-netmanager 的新版本提到 iStore 的两个官方仓库（PR 到 istore-repo:pending 与 openwrt-app-meta:main）
# 依赖：curl、jq、base64；环境变量 GH_TOKEN（PAT，repo 权限）必填
# 用法: GH_TOKEN=xxx VERSION=1.8.15 ./tools/publish_istore.sh
set -euo pipefail

OWNER=${OWNER:-District1655}
VERSION=${VERSION:?需要 VERSION}
RELEASE=${RELEASE:-1}
DIST=${DIST:-dist}
DRY_RUN=${DRY_RUN:-0}
PKG=luci-app-netmanager
UP_REPO=istoreos/istore-repo
UP_META=istoreos/openwrt-app-meta
# 固定分支名：每个仓库只保留一个自动分支 / 一个 PR，版本升级时强制更新同一分支内容，
# 避免每次发版都新开 PR 把上游 PR 列表刷满
BRANCH="auto/$PKG"
META_BRANCH="auto/app-meta-$PKG"
API=https://api.github.com

[ "$DRY_RUN" = "1" ] || : "${GH_TOKEN:?需要 GH_TOKEN（PAT）}"

say() { printf '%s\n' "$*" >&2; }

api() { # method path [body]
    local m=$1 p=$2 b=${3:-}
    if [ "$DRY_RUN" = "1" ]; then
        say "DRY: $m $p"
        echo '{}'
        return 0
    fi
    if [ -n "$b" ]; then
        printf '%s' "$b" | curl -fsS -X "$m" -H "Authorization: Bearer $GH_TOKEN" \
            -H "Accept: application/vnd.github+json" "$API$p" --data-binary @-
    else
        curl -fsS -X "$m" -H "Authorization: Bearer $GH_TOKEN" \
            -H "Accept: application/vnd.github+json" "$API$p"
    fi
}

jqv() { jq -r "$1"; }

blob_sha() { # repo file
    local repo=$1 f=$2 body
    base64 -w0 "$f" > /tmp/.istore_b64 || return 1
    body=$(jq -n --rawfile c /tmp/.istore_b64 '{content:$c,encoding:"base64"}')
    api POST "/repos/$repo/git/blobs" "$body" | jqv .sha
}

upstream_base() { # repo branch -> "<commit_sha> <tree_sha>"
    local repo=$1 br=$2 c
    if [ "$DRY_RUN" = "1" ]; then printf '%s %s' "dryrun0sha" "dryrun0tree"; return 0; fi
    c=$(api GET "/repos/$repo/git/ref/heads/$br" | jqv .object.sha)
    [ "$c" = "null" ] && { say "拿不到 $repo:$br 的最新提交"; return 1; }
    printf '%s %s' "$c" "$(api GET "/repos/$repo/git/commits/$c" | jqv .tree.sha)"
}

ensure_ref() { # repo branch sha
    local repo=$1 br=$2 sha=$3
    if [ "$DRY_RUN" = "1" ]; then say "DRY: ref $br -> $sha"; return 0; fi
    # v1.8.20：先 PATCH 强推已有分支，不再 DELETE + POST。
    # 之前删分支会让 GitHub 认为 PR 被关闭（#860/#861 都是这样自动 CLOSED），
    # 每个版本换一个新 PR，等于「固定分支复用 PR」没生效。
    if api PATCH "/repos/$repo/git/refs/heads/$br" \
        "$(jq -n --arg s "$sha" '{sha:$s,force:true}')" >/dev/null 2>&1; then
        say "==> 更新分支 $br（PR 保持不变）"
    else
        api POST "/repos/$repo/git/refs" \
            "$(jq -n --arg r "refs/heads/$br" --arg s "$sha" '{ref:$r,sha:$s}')" >/dev/null
        say "==> 新建分支 $br"
    fi
}

pr_open() { # repo head base title body
    local repo=$1 head=$2 base=$3 title=$4 body=$5 existing num
    if [ "$DRY_RUN" = "1" ]; then say "DRY: PR $repo $head -> $base"; echo "https://github.com/$repo/pulls"; return 0; fi
    existing=$(api GET "/repos/$repo/pulls?state=open&head=$OWNER:$head")
    num=$(printf '%s' "$existing" | jq -r 'if length > 0 then .[0].number else "" end')
    if [ -n "$num" ]; then
        # 固定分支：已存在同一个 PR，直接把标题与说明更新到最新版本
        say "==> $repo 复用已有 PR #$num，更新标题与说明"
        api PATCH "/repos/$repo/pulls/$num" \
            "$(jq -n --arg t "$title" --arg d "$body" '{title:$t,body:$d}')" >/dev/null
        printf '%s' "$existing" | jqv '.[0].html_url'
        return 0
    fi
    api POST "/repos/$repo/pulls" \
        "$(jq -n --arg t "$title" --arg h "$OWNER:$head" --arg b "$base" --arg d "$body" \
            '{title:$t,head:$h,base:$b,body:$d}')" | jqv .html_url
}

# ---------- 1. istore-repo：ipk + apk ----------
IPK=$(ls "$DIST"/*_all.ipk 2>/dev/null | head -1 || true)
APK=$(ls "$DIST"/*.apk 2>/dev/null | head -1 || true)
[ -n "$IPK" ] || { say "dist 里找不到 ipk，先跑 tools/build_ipk.py"; exit 1; }

read -r UP_PENDING PEND_TREE <<EOF
$(upstream_base "$UP_REPO" pending)
EOF
say "==> istore-repo pending 基线: $UP_PENDING"

ENTRIES=$(jq -n '[]')
IPK_BLOB=$(blob_sha "$OWNER/istore-repo" "$IPK")
ENTRIES=$(echo "$ENTRIES" | jq --arg p "bin/packages/all/nas_luci/$(basename "$IPK")" --arg s "$IPK_BLOB" '. + [{path:$p,mode:"100644",type:"blob",sha:$s}]')
if [ -n "$APK" ]; then
    APK_BLOB=$(blob_sha "$OWNER/istore-repo" "$APK")
    ENTRIES=$(echo "$ENTRIES" | jq --arg p "bin/apks/all/nas_luci/$(basename "$APK")" --arg s "$APK_BLOB" '. + [{path:$p,mode:"100644",type:"blob",sha:$s}]')
fi

# 固定分支复用 PR：把上一版本的 ipk/apk 从提交树里删掉，保证一个 PR 只有最新版本文件
OLD_LIST=$(api GET "/repos/$UP_REPO/git/trees/$PEND_TREE?recursive=1" | \
    jq -r --arg n "$PKG" '(.tree // [])[] | select(.type=="blob") | .path
        | select(contains("/nas_luci/") and contains($n))' 2>/dev/null || true)
if [ -n "$OLD_LIST" ]; then
    DEL=$(printf '%s\n' "$OLD_LIST" | jq -R -s \
        --arg a "bin/packages/all/nas_luci/$(basename "$IPK")" \
        --arg b "bin/apks/all/nas_luci/$(basename "${APK:-__none__}")" \
        'split("\n") | map(select(length > 0))
         | map(select(. != $a and . != $b))
         | map({path: ., mode: "100644", type: "blob", sha: null})')
    ENTRIES=$(echo "$ENTRIES" | jq --argjson d "$DEL" '. + $d')
fi

# 识别商店（上游 pending）当前在售版本，并抽取自该版本之后的全部 CHANGELOG 段落作为 PR 更新说明
STORE_VER=$(printf '%s\n' "$OLD_LIST" | sed -n "s|.*/${PKG}[_-]\([0-9][0-9.]*\)-r[0-9].*|\1|p" | head -1)
if [ -n "$STORE_VER" ]; then
    PR_VERB=update
    PR_HEADING="更新应用"
    if [ "$STORE_VER" = "$VERSION" ]; then
        PREV_VER=""
        PR_FROM="**商店当前版本**：\`$VERSION-r$RELEASE\`（同版本重发，以下为本版说明）"
    else
        PREV_VER="$STORE_VER"
        PR_FROM="**商店上一版**：\`$STORE_VER\` → 本次 \`$VERSION-r$RELEASE\`（含期间全部修复与更新）"
    fi
else
    PR_VERB=add
    PR_HEADING="新增应用"
    PREV_VER=""
    PR_FROM="**本版说明**"
fi

extract_updates() { # prev_ver：空则只取当前版；否则取到 prev（不含）为止的全部段落
    awk -v prev="$1" '
        FNR == 1 && NR > 1 { skip = 1 }   # 跨到下一个文件（归档）时先跳过文件头说明，等下一个 ### 标题
        /^### v[0-9]/ {
            skip = 0
            v = $2; sub(/^v/, "", v)
            if (prev != "" && v == prev) exit
            if (prev == "" && started) exit
            started = 1
        }
        started && !skip { print }
    ' docs/CHANGELOG.md docs/CHANGELOG-archive.md
}
UPDATES=$(extract_updates "$PREV_VER")
[ -n "$UPDATES" ] || UPDATES=$(extract_updates "")

TREE=$(api POST "/repos/$OWNER/istore-repo/git/trees" \
    "$(jq -n --arg bt "$PEND_TREE" --argjson t "$ENTRIES" '{base_tree:$bt,tree:$t}')" | jqv .sha)
COMMIT=$(api POST "/repos/$OWNER/istore-repo/git/commits" \
    "$(jq -n --arg m "add $PKG $VERSION-r$RELEASE" --arg tr "$TREE" --arg p "$UP_PENDING" \
        '{message:$m,tree:$tr,parents:[$p]}')" | jqv .sha)
ensure_ref "$OWNER/istore-repo" "$BRANCH" "$COMMIT"

IPK_PR=$(pr_open "$UP_REPO" "$BRANCH" "pending" \
    "$PR_VERB $PKG $VERSION-r$RELEASE" \
    "$(cat <<EOM
## $PR_HEADING：网络管理（$PKG）$VERSION-r$RELEASE

**开源仓库**：https://github.com/District1655/luci-app-netmanager （MIT）
**元数据 PR**：__META_PR__
$PR_FROM

一站式网络管理插件（由 luci-app-fwmanager 防火墙管理 + luci-app-dnssettings 上网设置合并而来），一个菜单统一管理端口转发、防火墙、访问日志、中国大陆 IP 访问限制、上网方式与双栈 DNS、静态 IP 分配。

### 本次更新内容

$UPDATES

### 功能说明

- **系统概览**：防火墙状态、端口统计、网络信息、IPv6 状态（WAN 全局地址 / PD 委派前缀 / LAN 分发地址）、WAN·LAN 双栈 DNS 分开展示
- **端口转发管理**：IPv4 / IPv6 DNAT 端口映射统一管理，支持 TCP / UDP / 双协议、单端口与端口范围；「IPv6 端口放行（直连）」独立展示，自动配套规则随映射增删与前缀跟随
- **防火墙规则管理**：自定义通信规则增删改 + 常用模板一键应用 + 源 IP / 目的 IP 粒度列
- **SSH 登录日志**：成功 / 失败记录 + 失败 IP 排行 Top 10 + 自动刷新
- **端口访问日志**：活跃连接、入站出站计数、拦截统计
- **IP 过滤**：仅中国大陆 IPv4 / IPv6 访问限制（独立 nft 表 inet netmanager / netmanager6，fw4 reload 不影响，订阅自动更新 + 开机 / WAN 重连自愈）、手动黑名单、手动白名单、放行上级网关
- **上网设置**：WAN 口上网方式（PPPoE / DHCP / 静态 IP）、LAN 口地址、IPv6 前缀请求与分发模式、WAN 上游 DNS 与 LAN 下发 DNS、dnsmasq 全局转发、WAN 侧加密 DNS（DoH，可自定义上游，全挂自动回退明文）、配置备份与应用
- **静态 IP 分配**：基于 MAC 绑定 IPv4 / hostid / ip6 / DUID，支持在线客户端一键绑定解绑、冲突检测
- **设置**：默认目标 IP、整插件配置备份恢复、插件在线更新、运行日志排错、一键卸载

### 界面预览

![功能预览](https://raw.githubusercontent.com/District1655/luci-app-netmanager/main/docs/images/netmanager-demo.gif)

> 预览动图使用示例数据渲染。更多说明见 [README 界面预览](https://github.com/District1655/luci-app-netmanager#界面预览)。

### 包说明

- 包名：\`$PKG\`，版本 \`$VERSION-r$RELEASE\`，Architecture: all / arch:noarch（纯脚本 + LuCI 页面 + 默认配置，无架构相关二进制）
- 已同时上传 ipk 与 apk：
  - \`bin/packages/all/nas_luci/$(basename "$IPK")\`
  - \`bin/apks/all/nas_luci/$(basename "${APK:-无}")\`
- 依赖：libc, luci-base, luci-compat, libuci-lua, nftables-json, curl, ca-bundle, jsonfilter
- 入口：/cgi-bin/luci/admin/netmanager
- 适配：iStoreOS 25.12+（apk） / iStoreOS 24.10 及 OpenWrt 23.05+（opkg），fw4 + nftables，Lua LuCI

### 提交检查

* [x] 文件已经上传（ipk + apk）
* [x] 目标分支为 pending
* [x] 元数据仓库 PR 已提交：__META_PR__

由 https://github.com/District1655/luci-app-netmanager 的 Release v$VERSION 构建提交。
EOM
)")

# ---------- 2. openwrt-app-meta：卡片元数据 ----------
read -r UP_META_SHA META_TREE <<EOF
$(upstream_base "$UP_META" main)
EOF

TMP_MK=$(mktemp)
sed -e "s/^PKG_VERSION:=.*/PKG_VERSION:=$VERSION/" \
    -e "s/^PKG_RELEASE:=.*/PKG_RELEASE:=$RELEASE/" \
    istore/app-meta/Makefile > "$TMP_MK"

MK_BLOB=$(blob_sha "$OWNER/openwrt-app-meta" "$TMP_MK")
PNG_BLOB=$(blob_sha "$OWNER/openwrt-app-meta" istore/app-meta/logo.png)
META_ENTRIES=$(jq -n --arg mk "$MK_BLOB" --arg png "$PNG_BLOB" '[
  {path:"applications/app-meta-'"$PKG"'/Makefile",mode:"100644",type:"blob",sha:$mk},
  {path:"applications/app-meta-'"$PKG"'/logo.png",mode:"100644",type:"blob",sha:$png}]')
rm -f "$TMP_MK"

META_TREE_NEW=$(api POST "/repos/$OWNER/openwrt-app-meta/git/trees" \
    "$(jq -n --arg bt "$META_TREE" --argjson t "$META_ENTRIES" '{base_tree:$bt,tree:$t}')" | jqv .sha)
META_COMMIT=$(api POST "/repos/$OWNER/openwrt-app-meta/git/commits" \
    "$(jq -n --arg m "app-meta-$PKG: bump to $VERSION" --arg tr "$META_TREE_NEW" --arg p "$UP_META_SHA" \
        '{message:$m,tree:$tr,parents:[$p]}')" | jqv .sha)
ensure_ref "$OWNER/openwrt-app-meta" "$META_BRANCH" "$META_COMMIT"

META_PR=$(pr_open "$UP_META" "$META_BRANCH" "main" \
    "app-meta-$PKG: $VERSION" \
    "$(cat <<EOM
## $PR_HEADING：网络管理（NetManager）$VERSION

**开源仓库**：https://github.com/District1655/luci-app-netmanager （MIT）
**运行包 PR**：$IPK_PR
$PR_FROM

一站式网络管理插件（由 luci-app-fwmanager 防火墙管理 + luci-app-dnssettings 上网设置合并而来），一个菜单统一管理端口转发、防火墙、访问日志、中国大陆 IP 访问限制、上网方式与双栈 DNS、静态 IP 分配。

### 本次更新内容

$UPDATES

### 功能简介

- **系统概览**：防火墙状态、端口统计、网络信息、IPv6 状态（WAN 全局地址 / PD 委派前缀 / LAN 分发地址）、WAN·LAN 双栈 DNS 分开展示
- **端口转发管理**：IPv4 / IPv6 DNAT 端口映射统一管理，支持 TCP / UDP / 双协议、单端口与端口范围；「IPv6 端口放行（直连）」独立展示
- **防火墙规则管理**：自定义通信规则增删改 + 常用模板一键应用 + 源 IP / 目的 IP 粒度列
- **SSH 登录日志**：成功 / 失败记录 + 失败 IP 排行 Top 10 + 自动刷新
- **端口访问日志**：活跃连接、入站出站计数、拦截统计
- **IP 过滤**：仅中国大陆 IPv4 / IPv6 访问限制、手动黑名单、手动白名单、放行上级网关
- **上网设置**：WAN 口上网方式（PPPoE / DHCP / 静态 IP）、LAN 口地址、IPv6 前缀与分发、双栈 DNS、dnsmasq 转发、加密 DNS（DoH）、配置备份与应用
- **静态 IP 分配**：基于 MAC 绑定 IPv4 / hostid / ip6 / DUID，支持一键绑定解绑与冲突检测
- **设置**：默认目标 IP、整插件配置备份恢复、插件在线更新、运行日志排错、一键卸载

### 界面预览

![功能预览](https://raw.githubusercontent.com/District1655/luci-app-netmanager/main/docs/images/netmanager-demo.gif)

> 预览动图使用示例数据渲染。更多说明见 [README 界面预览](https://github.com/District1655/luci-app-netmanager#界面预览)。

### 包信息

- 主包：$PKG（版本 $VERSION-r$RELEASE）
- 元数据包：app-meta-$PKG（本 PR，PKG_RELEASE=$RELEASE）
- 入口：/cgi-bin/luci/admin/netmanager
- 应用图标：logo.png（256×256）
- 官网 / 教程：https://github.com/District1655/luci-app-netmanager
- 适配：iStoreOS 25.12+（apk） / iStoreOS 24.10 及 OpenWrt 23.05+（opkg），fw4 + nftables

### 兼容性

已在 iStoreOS 24.10 / 25.12（x86_64）实机安装验证；纯脚本包，架构无关。
EOM
)")

# 两个 PR 互相引用：元数据 PR 建好后，把运行包 PR 说明里的占位符替换成真实链接
if [ "$DRY_RUN" != "1" ]; then
    IPK_NUM=${IPK_PR##*/}
    CUR_BODY=$(api GET "/repos/$UP_REPO/pulls/$IPK_NUM" | jq -r '.body // ""')
    NEW_BODY=$(printf '%s' "$CUR_BODY" | sed "s|__META_PR__|$META_PR|g")
    if [ "$NEW_BODY" != "$CUR_BODY" ]; then
        api PATCH "/repos/$UP_REPO/pulls/$IPK_NUM" \
            "$(jq -n --arg d "$NEW_BODY" '{body:$d}')" >/dev/null
        say "==> 已把元数据 PR 链接回填到运行包 PR #$IPK_NUM"
    fi
fi

say ""
say "istore-repo PR:     $IPK_PR"
say "openwrt-app-meta:   $META_PR"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
        echo "## iStore 自动提交结果"
        echo "- istore-repo: $IPK_PR"
        echo "- openwrt-app-meta: $META_PR"
    } >> "$GITHUB_STEP_SUMMARY"
fi
