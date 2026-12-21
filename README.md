# Nexus 私有源离线同步模板

基于 [`pnpm-airgap-next`](https://www.npmjs.com/package/pnpm-airgap-next) 把 pnpm 项目依赖闭包从公网镜像下载为离线 tgz，再发布到内网 Nexus npm hosted 仓库；支持增量同步、覆盖重传、发布清单导出与成功包清单上报。

> 本目录是**消费方模板**，不内置工具源码；工具通过 `devDependencies` 引入 `pnpm-airgap-next`。所有内网地址、token 均为占位符，接入前按下方清单替换。

## 目录结构

```
nexus-airgap-template/
├── package.json                  # scripts 调用 pnpm-airgap-next，声明 devDependencies
├── .npmrc.template               # 私有源鉴权模板（复制为 .npmrc 填真实 token）
├── .gitignore                    # 忽略产物、node_modules、本地 .npmrc
├── airgap/
│   ├── airgap.config.json        # fetch / publish / registryState 配置（地址占位）
│   ├── sync.sh                   # Linux/Mac 同步脚本
│   ├── sync.bat                   # Windows 同步脚本
│   └── packages/                 # 离线 tgz 与报告产物（不入库）
└── workspace/
    └── pnpm-lock.yaml.example    # 业务锁文件占位说明
```

## 前置要求

- Node.js `>= 24.15.0`
- 可访问的内网 Nexus npm **hosted** 仓库（Group 组仓库不能作为推送地址）
- 公网可访问的 npm 镜像（下载源）

## 三步接入

### 1. 安装工具包

`package.json` 已声明 `pnpm-airgap-next: ^2.6.0`。

```bash
# 包已发布到可访问 registry 时
pnpm install

# 包尚未发布、本地源码在相邻目录时，先 link 调试：
# pnpm link ../pnpm-airgap-next
```

### 2. 替换占位信息

按下表把模板中的占位值替换为真实环境值：

| 占位位置                                                  | 占位符 / 默认值                                      | 说明                                        |
| --------------------------------------------------------- | ---------------------------------------------------- | ------------------------------------------- |
| `airgap/airgap.config.json` → `publish.registryUrl`       | `http://your-nexus-host:8081/repository/npm-hosted/` | 内网 Nexus hosted 推送地址                  |
| `airgap/airgap.config.json` → `registryState.registryUrl` | 同上                                                 | 导出清单的目标仓库地址                      |
| `airgap/airgap.config.json` → `fetch.registryUrl`         | `https://registry.npmmirror.com/`                    | 公网下载镜像源                              |
| `.npmrc.template` → `_authToken`                          | `__NEXUS_TOKEN__`                                    | Nexus npm token / 密码                      |
| `.npmrc.template` → host key                              | `your-nexus-host:8081`                               | 必须与 registry URL 的 host + path 完全一致 |

```bash
cp .npmrc.template .npmrc
# 编辑 .npmrc 填入真实 token；.npmrc 已被 .gitignore 忽略，不会入库
```

### 3. 放入业务锁文件

```bash
cp /你的业务项目/pnpm-lock.yaml ./workspace/pnpm-lock.yaml
# 建议先在业务项目执行 pnpm install --lockfile-only 刷新锁文件
```

## 命令清单

两条入口等价：`package.json` scripts（`pnpm airgap:*`）与 `airgap/sync.sh` / `sync.bat`。

### 导出私服清单（日常同步前必跑）

> 推荐场景：先导出 Nexus 现有包版本快照，作为增量比对基准；独立命令，不下载、不发布。

```bash
pnpm airgap:state          # 别名 pnpm airgap:list
# 等价：bash airgap/sync.sh state
```

### 初始化空仓（全量下载 + 全量发布）

> 推荐场景：向空 Nexus hosted 首次灌入依赖闭包。

```bash
pnpm airgap:init
# 等价：bash airgap/sync.sh init
```

### 日常增量同步（预检跳过已存在版本）

> 推荐场景：日常持续同步；拉缺失包后发布，已存在版本自动跳过。**最常用**。

```bash
pnpm airgap:incr
# 等价：bash airgap/sync.sh incr
```

### 基于快照的大批量增量下载

> 推荐场景：大批量同步时对照已有快照跳过私服已存在包，减少重复下载。

```bash
pnpm airgap:incr-snapshot
# 等价：bash airgap/sync.sh incr-snapshot
```

### 覆盖重传（强制重新发布所有版本）

> 推荐场景：重建私服、修复快照包、版本更新；**前提：Nexus 仓库开启 Allow redeploy**。

```bash
pnpm airgap:full
# 等价：bash airgap/sync.sh full
```

### 仅下载 tgz，不发布

> 推荐场景：离线摆渡、提前缓存；不访问私服、不触发鉴权。

```bash
pnpm airgap:download
# 等价：bash airgap/sync.sh download
```

### 仅发布本地已有 tgz

> 推荐场景：离线包二次上传；不再下载，直接发布 `airgap/packages` 内已有 tgz。

```bash
pnpm airgap:publish
# 等价：bash airgap/sync.sh publish
```

### 发布预览（dry-run，不真实提交）

> 推荐场景：正式发布前校验待上传包列表；预览清单写入 `airgap/dryrun-report.json`。**上线前建议先跑**。

```bash
pnpm airgap:dryrun
# 等价：bash airgap/sync.sh dryrun
```

## 鉴权方式

- **默认（推荐，无人值守 / CI）**：读取根目录 `.npmrc` 或环境变量 `npm_config_*` / `NPM_TOKEN`，命令不带交互参数。
- **终端交互录入（可选）**：在命令后加 `--auth-prompt`，或脚本环境变量 `AIRGAP_AUTH=prompt`；用户名/密码终端录入、密码静默不回显、仅存进程内存。非 TTY 的 CI 环境不要使用。

## 产物与报告

| 文件                                  | 说明                                          |
| ------------------------------------- | --------------------------------------------- |
| `airgap/packages/*.tgz`               | 下载的离线依赖包                              |
| `airgap/nexus-state.json`             | 私服现有版本快照（`state` 导出）              |
| `airgap/published.json`               | 本轮成功上传包清单（`--publish-report` 输出） |
| `airgap/dryrun-report.json`           | dry-run 预览清单                              |
| `airgap/packages/publish-report.json` | 内置发布汇总 + 失败明细（HTTP 错误）          |

成功清单结构：

```json
{
  "timestamp": "2026-12-05T10:34:18.228Z",
  "registry": "http://your-nexus-host:8081/repository/npm-hosted/",
  "dryRun": false,
  "publishedCount": 2,
  "packages": [{ "name": "lodash", "version": "4.17.21" }]
}
```

## 私有 scope 排除 / 源路由（可选）

在 `airgap.config.json` 的 `fetch` 段配置，默认空、不启用：

```jsonc
{
  "fetch": {
    // 按 scope 排除，命中包不计入下载/发布
    "excludeScopes": ["@internal"],
    // 按包名精确排除
    "excludePackages": ["some-private-tool"],
    // scope -> registry 分流：命中包走对应私有源解析 tarball 与鉴权
    "scopeRegistries": {
      "@your-scope": "http://your-nexus-host:8081/repository/npm-hosted/",
    },
  },
}
```

## 典型流程

1. `pnpm airgap:state` 导出私服基准快照；
2. `pnpm airgap:dryrun` 预览待上传清单，核对无误；
3. `pnpm airgap:incr` 执行日常增量同步；
4. 查看 `airgap/published.json` 确认成功包，`airgap/packages/publish-report.json` 排查失败项。
