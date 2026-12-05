#!/usr/bin/env bash
# 測 review 的 make-review-dir 與 cleanup-review-dir。
#
#   bash plugins/code-review/tests/test-review-dir.sh
#
# 全部在一個拋棄式暫存目錄裡跑（自己的 TMPDIR 與拋棄式 repo），不碰真正的暫存目錄與任何遠端。
set -uo pipefail

SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")/../skills/review/scripts" && pwd)"
MAKE="$SCRIPTS/make-review-dir"
CLEAN="$SCRIPTS/cleanup-review-dir"

SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'chmod -R u+w "$SANDBOX" 2>/dev/null; rm -rf "$SANDBOX"' EXIT
export TMPDIR="$SANDBOX/tmp/"            # 刻意帶結尾斜線，驗證路徑會正規化
mkdir -p "$SANDBOX/tmp"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

REPO="$SANDBOX/demo-repo"
git init -q "$REPO"
git -C "$REPO" -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m init
cd "$REPO" || exit 1
echo "還沒 commit 的修改" > wip.txt   # 使用者原本的工作，任何情況都不能被動到

pass=0; failed=0
ok()  { pass=$((pass + 1)); echo "✅ $1"; }
bad() { failed=$((failed + 1)); echo "❌ $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
registered() { git worktree list --porcelain | grep -qxF "worktree $1"; }

start=$(date +%s)

# 建立：路徑在正規化後的暫存目錄底下、格式正確、是空目錄
d=$("$MAKE" 7)
real_tmp="$(cd "$TMPDIR" && pwd -P)"
check "make：路徑在正規化後的暫存目錄底下（沒有 //）" '[ "${d%/*}" = "$real_tmp" ] && [[ "$d" != *//* ]]'
check "make：名稱格式 review-pr-<編號>-六碼" '[[ "${d##*/}" =~ ^review-pr-7-[A-Za-z0-9]{6}$ ]]'
check "make：參數不合法時拒絕" '! "$MAKE" "" 2>/dev/null && ! "$MAKE" abc 2>/dev/null'

# 已 checkout 的 worktree：清掉，且跟 git worktree list 的路徑對得上
git worktree add -q --detach "$d"
"$CLEAN" "$d" 7 >/dev/null
check "clean：已 checkout 的 worktree 移除、登記也清掉" '[ ! -e "$d" ] && ! registered "$d"'

# 還沒 checkout 的 worktree（fetch 或 checkout 失敗的情況）：單一個 --force 就能清
d=$("$MAKE" 7); git worktree add -q --detach --no-checkout "$d"
"$CLEAN" "$d" 7 >/dev/null
check "clean：還沒 checkout 的 worktree 也能移除" '[ ! -e "$d" ] && ! registered "$d"'

# 非英文介面：不靠比對錯誤訊息，結果一樣
d=$("$MAKE" 7); git worktree add -q --detach --no-checkout "$d"
LC_ALL=zh_CN.UTF-8 LANGUAGE=zh_CN "$CLEAN" "$d" 7 >/dev/null 2>&1
check "clean：簡體中文介面也能移除" '[ ! -e "$d" ] && ! registered "$d"'

# 被鎖住的 worktree：拒絕、保留原狀
d=$("$MAKE" 7); git worktree add -q --detach "$d"; git worktree lock "$d"
check "clean：被鎖住的 worktree 回報失敗" '! "$CLEAN" "$d" 7 2>/dev/null'
check "clean：被鎖住的 worktree 保留原狀" '[ -d "$d" ] && registered "$d"'
git worktree unlock "$d"; git worktree remove --force "$d"

# worktree add 沒成功：空目錄用 rmdir
d=$("$MAKE" 7)
"$CLEAN" "$d" 7 >/dev/null
check "clean：不是 worktree 的空目錄用 rmdir 刪掉" '[ ! -e "$d" ]'

# 不是 worktree、也不是空目錄：不刪
d=$("$MAKE" 7); echo x > "$d/file"
check "clean：不是空目錄時回報失敗" '! "$CLEAN" "$d" 7 2>/dev/null'
check "clean：不是空目錄時保留檔案" '[ -f "$d/file" ]'

# 別場審查的目錄（編號不同）：不碰
other=$("$MAKE" 8); git worktree add -q --detach "$other"
check "clean：編號對不上時拒絕" '! "$CLEAN" "$other" 7 2>/dev/null'
check "clean：別場審查的 worktree 保留原狀" '[ -d "$other" ] && registered "$other"'

# 名稱像、但不在暫存目錄底下：不碰
fake="$SANDBOX/review-pr-7-abcdef"; git worktree add -q --detach "$fake"
check "clean：不在暫存目錄底下時拒絕" '! "$CLEAN" "$fake" 7 2>/dev/null'
check "clean：不在暫存目錄底下的 worktree 保留原狀" '[ -d "$fake" ] && registered "$fake"'

# 目錄與登記都已不存在：正常結束
d=$("$MAKE" 7); rmdir "$d"
check "clean：目錄已不存在時正常結束" '"$CLEAN" "$d" 7 >/dev/null'

# 不在 git repo 裡：拒絕
d=$("$MAKE" 7)
check "clean：不在 git repo 裡時拒絕" '! (cd "$SANDBOX" && "$CLEAN" "$d" 7 2>/dev/null)'
check "clean：不在 git repo 裡時保留目錄" '[ -d "$d" ]'

check "使用者原本的未 commit 修改沒被動到" '[ "$(cat wip.txt)" = "還沒 commit 的修改" ]'

echo "── 通過 ${pass}、失敗 ${failed}，耗時 $(( $(date +%s) - start )) 秒"
[ "$failed" -eq 0 ]
