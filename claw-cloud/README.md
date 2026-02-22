# Claw Cloud：智能自适应 VLESS + WS + Cloudflare Tunnel 容器

这个目录提供一个可直接部署到 **Claw Cloud** 的容器方案：

- 内置 `Xray-core`：提供 `VLESS + WS` 入站。
- 内置 `cloudflared`：用 Tunnel 暴露服务，无需开放公网端口。
- 自适应守护：当 `xray` 或 `cloudflared` 异常退出时自动拉起。

## 1. 准备参数

部署前请先准备：

1. `UUID`：VLESS 用户 ID（必须是合法 UUID）。
2. `TUNNEL_TOKEN`：Cloudflare Zero Trust Tunnel Token。
3. `TUNNEL_HOSTNAME`：可选，便于配置文件可读；不填也可运行。

## 2. 在 Claw Cloud 创建容器

### 方式 A：直接从仓库构建

- Build Context：本仓库根目录
- Dockerfile：`claw-cloud/Dockerfile`

### 方式 B：本地构建后推镜像

```bash
docker build -t your-registry/cf-vless-tunnel:latest -f claw-cloud/Dockerfile claw-cloud
```

## 3. 环境变量

| 变量名 | 必填 | 默认值 | 说明 |
|---|---|---:|---|
| `UUID` | 是 | - | VLESS UUID |
| `TUNNEL_TOKEN` | 是 | - | Cloudflare Tunnel Token |
| `WS_PATH` | 否 | `/vless` | WS 路径 |
| `XRAY_PORT` | 否 | `10000` | Xray 监听端口 |
| `TUNNEL_HOSTNAME` | 否 | 空 | Tunnel 对应域名 |
| `CF_EDGE_PROTOCOL` | 否 | `auto` | `auto` / `quic` / `http2` |
| `HEALTHCHECK_INTERVAL` | 否 | `30` | 健康检查间隔（秒） |

## 4. 节点示例

假设：

- 你的域名为 `edge.example.com`
- `UUID=11111111-1111-1111-1111-111111111111`
- `WS_PATH=/vless`
- TLS 由 Cloudflare Tunnel 提供

则 VLESS URL（示例）：

```text
vless://11111111-1111-1111-1111-111111111111@edge.example.com:443?encryption=none&security=tls&sni=edge.example.com&type=ws&host=edge.example.com&path=%2Fvless#claw-cloud-vless
```

## 5. 智能自适应逻辑

容器内 `entrypoint.sh` 会：

1. 生成 `/etc/xray/config.json` 与 `/etc/cloudflared/config.yml`。
2. 启动 `xray` 与 `cloudflared`。
3. 周期性检查二者进程状态。
4. 若任一进程崩溃，自动重启对应进程。

这就是“智能自适应”的核心：无需人工值守，服务异常可自愈。
