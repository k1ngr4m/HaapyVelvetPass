# AGENTS.md

本文件面向在 `HappyGuoPai`（过牌 / VelvetPass）仓库中协作的 AI Agent 与开发者，约定项目结构、三端版本号管理规则、研发流程与服务端发布规范。

## 项目概览

`HappyGuoPai` 是暗夜黑金风格的线上/线下聚会桌游项目，包含三个子目录：

- `server/`：Go 实时房间服务端（REST + WebSocket，默认监听 `:18421`）
- `ios/`：原生 SwiftUI 客户端（iOS 16.0+，无第三方依赖）
- `miniprogram/`：Taro + React + TypeScript 微信小程序端

## 三端统一版本号规则

三端均遵循 **语义化版本 SemVer（`MAJOR.MINOR.PATCH`）**，统一从 `0.1.0` 起步，**各端版本号独立递增**（便于按端单独发布与回溯）：

- **`PATCH`**（如 `0.1.0` -> `0.1.1`）：Bug 修复、文案/样式微调、内部优化或重构。
- **`MINOR`**（如 `0.1.1` -> `0.2.0`）：向后兼容的新功能、新游戏、新页面或新接口。
- **`MAJOR`**（如 `0.x.y` -> `1.0.0`）：破坏性协议/架构变更或正式大版本里程碑。

### 各端版本号单一真相源（Single Source of Truth）

| 端 | 维护位置 | 附加元信息 | 展示/检查方式 |
| --- | --- | --- | --- |
| **Server (`server/`)** | `server/internal/version/version.go` 的 `Version` | `GitCommit`、`BuildTime`（`deploy.sh` 通过 `-ldflags` 自动注入） | `/health` 接口、启动日志、`./velvetpass-server -version` |
| **iOS (`ios/`)** | `ios/VelvetPass.xcodeproj/project.pbxproj` 的 `MARKETING_VERSION`（语义化版本）与 `CURRENT_PROJECT_VERSION`（单调递增整数 Build 号：`1, 2, 3...`） | `Info.plist` 使用 `$(MARKETING_VERSION)` 与 `$(CURRENT_PROJECT_VERSION)` 引用，严禁硬编码 | `AppVersion.fullDisplay`（如 `v0.1.0 (1)`），展示在大厅底部与「服务端连接设置」弹窗 |
| **微信小程序 (`miniprogram/`)** | `miniprogram/package.json` 的 `version` 字段 | `config/index.ts` 通过 `defineConstants` 注入 `__APP_VERSION__`、`__BUILD_TIME__`；正式发布版同步感知微信 `miniProgram.version` | `formatClientVersion()`（如 `v0.1.0` / `v0.1.0 (dev)`），展示在大厅底部与「服务端连接设置」弹窗 |

### 版本递增约定

- **修改 `server/` 代码**：发布前必须递增 `server/internal/version/version.go` 的 `Version`。
- **修改 `ios/` 代码**：每次合入/提测/发版前，按变更级别递增 `MARKETING_VERSION`，并始终将 `CURRENT_PROJECT_VERSION` +1（所有 Target 配置保持同步）。
- **修改 `miniprogram/` 代码**：每次发版或提交功能改动前，按变更级别递增 `miniprogram/package.json` 的 `version`（上传微信开发者工具审核时填写相同版本号）。

## 服务端部署规范（必读）

只要修改了 `server/` 目录下的代码（含业务逻辑、协议、路由、配置或部署脚本），在完成改动后 **必须** 执行以下步骤：

1. **递增服务端版本号**
   - 更新 `server/internal/version/version.go` 的 `Version`。
   - `GitCommit` 与 `BuildTime` 会在执行部署脚本时自动注入，无需手动修改。

2. **运行服务端测试**
   ```bash
   cd server
   go test -v -race ./...
   ```

3. **重新部署到生产服务器 `ubuntu@49.235.23.27`**
   ```bash
   cd server
   ./deploy/deploy.sh
   ```
   - 部署目标：`ubuntu@49.235.23.27`
   - 远程目录：`/opt/velvetpass`
   - systemd 服务：`velvetpass.service`（端口 `18421`）
   - 脚本会自动交叉编译 `linux/amd64` 二进制、上传替换、重启服务，并在远端调用 `http://127.0.0.1:18421/health` 验证。

4. **核对线上版本**
   - 确认部署脚本末尾 `/health` 返回的 `version`、`gitCommit`、`buildTime` 与本次发布一致，且 `status` 为 `"ok"`。

## 常用研发命令

### Server (`server/`)
```bash
cd server
go test -v -race ./...        # 运行测试（含竞态检测）
go run ./cmd/server -version  # 查看当前服务端版本
go run ./cmd/server           # 本地启动（默认 :18421）
./deploy/deploy.sh            # 交叉编译并部署到 ubuntu@49.235.23.27
```

### MiniProgram (`miniprogram/`)
```bash
cd miniprogram
pnpm typecheck                # TypeScript 类型检查
pnpm build:weapp              # 构建微信小程序产物
pnpm build:h5                 # 构建 H5 产物
```

### iOS (`ios/`)
- 使用 Xcode 打开 `ios/VelvetPass.xcodeproj`，选择 `VelvetPass` Scheme 运行或执行 `VelvetPassTests`。
- 默认连接 `49.235.23.27:18421`，可在首页右上角在线状态胶囊中切换本地或自定义服务端地址。
