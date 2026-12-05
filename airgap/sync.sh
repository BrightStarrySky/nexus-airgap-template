#!/usr/bin/env bash
# ============================================================================
# Nexus 私有源同步脚本（Linux / Mac），底层使用 pnpm-airgap-next。
#
# 命令：
#   bash airgap/sync.sh state           导出 Nexus 现有包清单 -> airgap/nexus-state.json
#   bash airgap/sync.sh init            初始化空仓：全量下载 + 全量发布
#   bash airgap/sync.sh incr            增量：拉缺失包 -> 发布（已存在预检跳过）
#   bash airgap/sync.sh incr-snapshot   对照快照增量下载 -> 发布
#   bash airgap/sync.sh full            覆盖重传（需 Nexus 开启 Allow redeploy）
#   bash airgap/sync.sh download        仅下载 tgz，不发布
#   bash airgap/sync.sh publish         仅发布本地已有 tgz
#   bash airgap/sync.sh dryrun           发布预览（dry-run，不实际上传）
#
# 可选环境变量：
#   LOCKFILE=<路径>     指定 lockfile（默认 ./workspace/pnpm-lock.yaml）
#   AIRGAP_AUTH=prompt  改为终端交互录入账号密码（默认走 .npmrc / 环境变量鉴权）
#   REPORT_FILE=<path>  覆盖成功清单输出路径（默认 airgap/published.json）
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT_DIR}"

CFG="airgap/airgap.config.json"
PACKAGES_DIR="airgap/packages"
STATE_FILE="airgap/nexus-state.json"
LOCKFILE="${LOCKFILE:-./workspace/pnpm-lock.yaml}"

# 鉴权方式：默认读 .npmrc / 环境变量；AIRGAP_AUTH=prompt 时交互录入
AUTH_FLAG=""
if [ "${AIRGAP_AUTH:-}" = "prompt" ]; then
  AUTH_FLAG="--auth-prompt"
fi

# 入口探测：本地 node_modules/.bin > 全局 > npx
if [ -x "node_modules/.bin/pnpm-airgap-next" ]; then
  BIN=("node_modules/.bin/pnpm-airgap-next")
elif command -v pnpm-airgap-next >/dev/null 2>&1; then
  BIN=(pnpm-airgap-next)
else
  BIN=(npx pnpm-airgap-next)
fi

echo "项目根目录 : ${ROOT_DIR}"
echo "Lockfile   : ${LOCKFILE}"
echo "配置文件   : ${CFG}"
echo "工具入口   : ${BIN[*]}"
echo

cmd_fetch() {
  local state_arg=()
  if [ -f "${STATE_FILE}" ]; then state_arg=(--registry-state "${STATE_FILE}"); fi
  "${BIN[@]}" fetch -c "${CFG}" -l "${LOCKFILE}" -o "${PACKAGES_DIR}" "${state_arg[@]}"
}

cmd_publish() {
  local report="${REPORT_FILE:-airgap/published.json}"
  local is_dry=0 a
  for a in "$@"; do [ "$a" = "--dry-run" ] && is_dry=1; done
  [ $is_dry -eq 1 ] && report="airgap/dryrun-report.json"
  "${BIN[@]}" publish -c "${CFG}" -p "${PACKAGES_DIR}" ${AUTH_FLAG} --publish-report "${report}" "$@"
}

case "${1:-}" in
  state|export-state|list)
    echo "===== 导出 Nexus 现有包清单（仅快照，不下载、不发布） ====="
    "${BIN[@]}" registry-state export -c "${CFG}" -o "${STATE_FILE}" ${AUTH_FLAG}
    ;;
  init)
    echo "===== 初始化空 Nexus 仓库（全量拉取 + 发布） ====="
    cmd_fetch
    cmd_publish
    ;;
  incr)
    echo "===== 增量同步：拉缺失包 -> 发布（已存在版本预检跳过） ====="
    [ -f "${STATE_FILE}" ] || echo "提示：未发现快照 ${STATE_FILE}；如需减少重复下载，可先执行 bash airgap/sync.sh state"
    cmd_fetch
    cmd_publish
    ;;
  incr-snapshot)
    echo "===== 快照增量：对照 nexus-state.json 只拉缺失包 -> 发布 ====="
    cmd_fetch
    cmd_publish
    ;;
  full)
    echo "===== 全量覆盖重传（Nexus 须开启 Allow redeploy） ====="
    cmd_fetch
    cmd_publish --no-skip-existing
    ;;
  download)
    echo "===== 仅下载 tgz，不发布 ====="
    cmd_fetch
    ;;
  publish)
    echo "===== 仅发布本地 packages 到 Nexus ====="
    cmd_publish
    ;;
  dryrun)
    echo "===== 发布预览（dry-run，不上传） ====="
    cmd_publish --dry-run
    ;;
  *)
    echo "用法：bash airgap/sync.sh <命令>"
    echo "  state | list          导出私服现有包清单快照"
    echo "  init                初始化空仓（全量下载 + 发布）"
    echo "  incr                增量同步（预检跳过已存在版本）"
    echo "  incr-snapshot       基于快照增量下载 + 发布"
    echo "  full                覆盖重传（允许 redeploy 前提下）"
    echo "  download            仅下载 tgz"
    echo "  publish             仅发布本地 tgz"
    echo "  dryrun              发布预览"
    exit 1
    ;;
esac
