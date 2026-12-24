# AGENTS.md

本文件面向在 `HappyGuoPai`（过牌 / VelvetPass）仓库中协作的 AI Agent 与开发者，约定协作与需求澄清规范、项目结构、三端版本号与分支发布规则、研发流程与服务端部署规范。

## 协作与需求澄清规范（必读）

- **禁止猜测需求**：在不能完全理解用户需求、或存在未明确的细节/边界条件时，**必须**使用 `AskUserQuestion`（`ask_question`）工具向用户提问以澄清需求。
- **追问至完全明确**：可以持续多轮询问，直到对需求范围、交互细节、数据结构或验收标准完全清楚为止，再开始动手修改代码。

## UI 与设计原则

- Avoid unnecessary secondary labels and descriptions. Let the layout do the explaining.

## 项目概览

`HappyGuoPai` 是暗夜黑金风格的线上/线下聚会桌游项目，包含三个子目录：

- `server/`：Go 实时房间服务端（REST + WebSocket，默认监听 `:18421`）
- `ios/`：原生 SwiftUI 客户端（iOS 16.0+，无第三方依赖）
- `miniprogram/`：Taro + React + TypeScript 微信小程序端

## 三端版本号与分支发布规则

三端均遵循 **语义化版本 SemVer（`MAJOR.MINOR.PATCH`）**，**各端版本号独立维护与递增**（便于按端单独迭代与回溯）：

- **`PATCH`**（如 `0.3.1` -> `0.3.2`）：Bug 修复、文案/样式微调、内部优化或重构。
- **`MINOR`**（如 `0.3.1` -> `0.4.0`）：向后兼容的新功能、新游戏、新页面或新接口。
- **`MAJOR`**（如 `0.x.y` -> `1.0.0`）：破坏性协议/架构变更或正式大版本里程碑。

### 开发期四段版本号（`MAJOR.MINOR.PATCH.NNNN`）

- **日常改动不递增主/次/修订号**：修复 Bug、新增功能或日常编译验证时，**不要**主动递增 `MAJOR.MINOR.PATCH`。
- **递增第 4 段构建号**：每次改动并编译/构建时，仅将第 4 段构建号 `+1`（4 位补零，从 `0001` 起步），三端均统一写死四段格式：
  - 示例：当前版本为 `0.3.1` -> 修复一个 Bug 并编译后改为 `0.3.1.0001` -> 再加一个功能并编译后改为 `0.3.1.0002`。

### 正式发布与分支合并流程

- **开发在版本/功能分支进行**：日常迭代都在非 `main` 分支上推进，仅递增第 4 段构建号。
- **显式触发正式发布**：只有当用户明确说「**发布 `x.y.z` 版本**」（例如「发布 `0.3.1` 版本」）时，才执行正式发布动作：
  1. 将对应端版本号去掉第 4 段，更新为正式三段版本号 `x.y.z`（例如 `0.3.1.0002` -> `0.3.1`）。
  2. 将当前分支合并到 `main`（**仅本地合并，不打 Git Tag，也不自动 `git push`**）。
- **下个版本立项**：合并完成后，由用户评估后续需求应定位为 `PATCH`（如 `0.3.2`）还是 `MINOR`（如 `0.4.0`），再从 `main` 拉取新分支开启下一轮开发。

### 各端版本号单一真相源（Single Source of Truth）

| 端 | 维护位置 | 开发期 / 正式发布格式 | 附加元信息 | 展示/检查方式 |
| --- | --- | --- | --- | --- |
| **Server (`server/`)** | `server/internal/version/version.go` 的 `Version` | 开发期 `x.y.z.0001`；正式发布 `x.y.z` | `GitCommit`、`BuildTime`（`deploy.sh` 通过 `-ldflags` 自动注入） | `/health` 接口、启动日志、`./velvetpass-server -version` |
| **iOS (`ios/`)** | `ios/VelvetPass.xcodeproj/project.pbxproj` 的 `MARKETING_VERSION` 与 `CURRENT_PROJECT_VERSION`（单调递增整数 Build 号） | `MARKETING_VERSION`：开发期 `x.y.z.0001`，正式发布 `x.y.z` | `Info.plist` 使用 `$(MARKETING_VERSION)` 与 `$(CURRENT_PROJECT_VERSION)` 引用，严禁硬编码 | `AppVersion.fullDisplay`（如 `v0.3.1.0001 (12)`），展示在大厅底部与「服务端连接设置」弹窗 |
| **微信小程序 (`miniprogram/`)** | `miniprogram/package.json` 的 `version` 字段 | 开发期 `x.y.z.0001`；正式发布 `x.y.z` | `config/index.ts` 通过 `defineConstants` 注入 `__APP_VERSION__`、`__BUILD_TIME__`；正式发布版同步感知微信 `miniProgram.version` | `formatClientVersion()`（如 `v0.3.1.0001` / `v0.3.1`），展示在大厅底部与「服务端连接设置」弹窗 |

### 各端版本递增约定

- **修改 `server/` 代码**：日常改动并编译/部署前，递增 `server/internal/version/version.go` 的第 4 段构建号（如 `0.4.0` -> `0.4.0.0001`）；仅在用户要求发布正式版本时改为三段 `x.y.z`。
- **修改 `ios/` 代码**：日常改动并编译前，递增 `MARKETING_VERSION` 的第 4 段构建号（如 `0.6.0` -> `0.6.0.0001`），并同步将 `CURRENT_PROJECT_VERSION` `+1`（所有 Target 配置保持一致）；仅在用户要求发布正式版本时将 `MARKETING_VERSION` 改为三段 `x.y.z`。
- **修改 `miniprogram/` 代码**：日常改动并编译前，递增 `miniprogram/package.json` 中 `version` 的第 4 段构建号（如 `0.5.0` -> `0.5.0.0001`）；仅在用户要求发布正式版本时改为三段 `x.y.z`（上传微信开发者工具审核时填写相同版本号）。

## 服务端部署规范（必读）

只要修改了 `server/` 目录下的代码（含业务逻辑、协议、路由、配置或部署脚本），在完成改动后 **必须** 执行以下步骤：

1. **更新服务端版本号**
   - 日常开发/修复部署：递增 `server/internal/version/version.go` 的 `Version` 第 4 段构建号（如 `0.4.0.0001` -> `0.4.0.0002`），不要直接递增 `MAJOR.MINOR.PATCH`。
   - 正式版本发布（用户明确指定发布 `x.y.z` 时）：将 `Version` 更新为正式三段版本号 `x.y.z`。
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
