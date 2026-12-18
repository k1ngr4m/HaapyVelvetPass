# 过牌（VelvetPass）

暗夜黑金风格的线上/线下聚会桌游 iOS 应用与 Go 实时房间服务端。每位玩家各自持手机进房，由 App 与服务端共同担任「上帝/法官」，支持多游戏插件化扩展。

## 目录结构

```text
HappyGuoPai/
├── server/          # Go 实时房间服务端（WebSocket + REST，监听 :18421）
└── ios/             # 原生 SwiftUI 客户端（iOS 16.0+，无第三方依赖）
```

## 服务端运行与部署

```bash
# 本地单元测试（含竞态检测）
cd server
go test -v -race ./...

# 本地启动（默认端口 18421）
go run ./cmd/server

# 一键交叉编译并部署至 ubuntu@49.235.23.27:18421
./deploy/deploy.sh
```

> 请确保云服务器安全组已放行 **TCP `18421`** 入站端口。

## iOS 客户端运行

1. 使用 Xcode 打开 `ios/VelvetPass.xcodeproj`。
2. 选择 `VelvetPass` Scheme 及任意 iOS 16+ 模拟器或真机运行。
3. 默认连接服务端 `49.235.23.27:18421`（可在首页右上角在线状态胶囊内切换本地或自定义服务器地址）。
