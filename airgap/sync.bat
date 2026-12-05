@echo off
REM ============================================================================
REM Nexus 私有源同步脚本（Windows），底层使用 pnpm-airgap-next。
REM
REM   airgap\sync.bat state            导出 Nexus 现有包清单快照
REM   airgap\sync.bat init             初始化空仓（全量下载 + 发布）
REM   airgap\sync.bat incr             增量同步（预检跳过已存在版本）
REM   airgap\sync.bat incr-snapshot    基于快照增量下载 + 发布
REM   airgap\sync.bat full             覆盖重传（需 Nexus 允许 redeploy）
REM   airgap\sync.bat download         仅下载 tgz
REM   airgap\sync.bat publish          仅发布本地 tgz
REM   airgap\sync.bat dryrun           发布预览（dry-run）
REM
REM 环境变量：LOCKFILE 指定 lockfile；AIRGAP_AUTH=prompt 改为交互录入。
REM ============================================================================
setlocal

set "ROOT_DIR=%~dp0.."
cd /d "%ROOT_DIR%"

set "CFG=airgap\airgap.config.json"
set "PACKAGES_DIR=airgap\packages"
set "STATE_FILE=airgap\nexus-state.json"
if not defined LOCKFILE set "LOCKFILE=.\workspace\pnpm-lock.yaml"

REM 鉴权方式：默认 .npmrc / 环境变量；AIRGAP_AUTH=prompt 交互录入
set "AUTH_FLAG="
if /I "%AIRGAP_AUTH%"=="prompt" set "AUTH_FLAG=--auth-prompt"

REM 入口：本地 node_modules\.bin > 全局 > npx
if exist "node_modules\.bin\pnpm-airgap-next.cmd" (
    set "BIN=node_modules\.bin\pnpm-airgap-next.cmd"
) else (
    where pnpm-airgap-next >nul 2>&1 && (set "BIN=pnpm-airgap-next") || (set "BIN=npx pnpm-airgap-next")
)

echo 项目根目录 : %ROOT_DIR%
echo Lockfile   : %LOCKFILE%
echo 配置文件   : %CFG%
echo 工具入口   : %BIN%
echo.

if "%1"=="state" goto export_state
if "%1"=="list" goto export_state

if "%1"=="init" (
    echo ===== 初始化空 Nexus（全量拉取 + 发布） =====
    %BIN% fetch -c "%CFG%" -l "%LOCKFILE%" -o "%PACKAGES_DIR%"
    %BIN% publish -c "%CFG%" -p "%PACKAGES_DIR%" %AUTH_FLAG% --publish-report airgap\published.json
) else if "%1"=="incr" (
    echo ===== 增量同步：拉缺失包 -^> 发布（已存在预检跳过） =====
    %BIN% fetch -c "%CFG%" -l "%LOCKFILE%" -o "%PACKAGES_DIR%"
    %BIN% publish -c "%CFG%" -p "%PACKAGES_DIR%" %AUTH_FLAG% --publish-report airgap\published.json
) else if "%1"=="incr-snapshot" (
    echo ===== 快照增量：对照 nexus-state.json 只拉缺失包 -^> 发布 =====
    %BIN% fetch -c "%CFG%" -l "%LOCKFILE%" -o "%PACKAGES_DIR%" --registry-state "%STATE_FILE%"
    %BIN% publish -c "%CFG%" -p "%PACKAGES_DIR%" %AUTH_FLAG% --publish-report airgap\published.json
) else if "%1"=="full" (
    echo ===== 全量覆盖重传（Nexus 须开启 Allow redeploy） =====
    %BIN% fetch -c "%CFG%" -l "%LOCKFILE%" -o "%PACKAGES_DIR%"
    %BIN% publish -c "%CFG%" -p "%PACKAGES_DIR%" --no-skip-existing %AUTH_FLAG% --publish-report airgap\published.json
) else if "%1"=="download" (
    echo ===== 仅下载 tgz，不发布 =====
    %BIN% fetch -c "%CFG%" -l "%LOCKFILE%" -o "%PACKAGES_DIR%"
) else if "%1"=="publish" (
    echo ===== 仅发布本地 tgz 到 Nexus =====
    %BIN% publish -c "%CFG%" -p "%PACKAGES_DIR%" %AUTH_FLAG% --publish-report airgap\published.json
) else if "%1"=="dryrun" (
    echo ===== 发布预览（dry-run，不上传） =====
    %BIN% publish -c "%CFG%" -p "%PACKAGES_DIR%" --dry-run %AUTH_FLAG% --publish-report airgap\dryrun-report.json
) else (
    echo 用法：airgap\sync.bat ^<命令^>
    echo   state/list         导出私服清单快照
    echo   init               初始化空仓
    echo   incr               增量同步
    echo   incr-snapshot      快照增量
    echo   full               覆盖重传
    echo   download           仅下载 tgz
    echo   publish            仅发布本地 tgz
    echo   dryrun            发布预览
)
goto end

:export_state
echo ===== 导出 Nexus 现有包清单（仅快照，不下载、不发布） =====
%BIN% registry-state export -c "%CFG%" -o "%STATE_FILE%" %AUTH_FLAG%

:end
endlocal
pause
