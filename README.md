# antigravity-lite-proxy

极简、零 DLL 注入的 Windows 本地代理启动器，让 **Google Antigravity** 在**不开启系统代理 / TUN** 的情况下通过本地 Clash（Mihomo）端口转发流量。

## 为什么做这个

相比自带监控面板、多账号库、自动更新与 `version.dll` Hook 注入的重型代理插件，本项目只包含 **3 个纯文本文件（约 5 KB）**：

| 文件 | 作用 |
| :--- | :--- |
| `proxy.config.json` | 配置 Clash 地址/端口、免代理规则、客户端路径及额外启动参数 |
| `launch.ps1` | 150ms 探测 Clash 端口、注入代理环境变量并带 Chromium 代理参数启动 `Antigravity.exe` |
| `launch-silent.vbs` | 静默启动壳（`wscript.exe`），供快捷方式调用，消除 PowerShell 黑框闪烁 |

## 工作原理

启动 `Antigravity.exe` 时同时完成两层代理配置：

1. **Chromium / Electron 层**：通过 `--proxy-server=http://<host>:<port>` 与 `--proxy-bypass-list=...` 接管客户端界面与 Webview 流量。
2. **子进程环境变量层**：注入 `HTTP_PROXY`、`HTTPS_PROXY`、`NO_PROXY`、`NODE_USE_ENV_PROXY=1`，由 `language_server.exe` 及终端内的 CLI 工具（`curl`、`git`、`npm`、`python` 等）自动继承。

> **说明**：`extraArgs` 默认携带 `--remote-debugging-port=0`，以便与 `antigravity-codex-theme` 等依赖 CDP 的本地工具和平共存；如不需要，可在 `proxy.config.json` 中置空 `[]`。

## 快速使用

1. 将本仓库放到任意固定目录（例如 `D:\Tools\antigravity-lite-proxy`）。
2. 按需修改 `proxy.config.json` 中的 `port`（默认 `7897`，适配 Clash Verge / Mihomo mixed-port）：
   ```json
   {
     "host": "127.0.0.1",
     "port": 7897,
     "noProxy": "localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16",
     "antigravityExe": "%LOCALAPPDATA%\\Programs\\Antigravity\\Antigravity.exe",
     "extraArgs": ["--remote-debugging-port=0"],
     "warnIfOffline": true
   }
   ```
3. 新建或修改桌面/开始菜单快捷方式：
   - **目标**：`C:\Windows\System32\wscript.exe "D:\Tools\antigravity-lite-proxy\launch-silent.vbs"`
   - **起始位置**：`%LOCALAPPDATA%\Programs\Antigravity`
   - **图标**：`%LOCALAPPDATA%\Programs\Antigravity\Antigravity.exe`

> [!TIP]
> 建议将快捷方式命名为独立名称（如 `Antigravity Proxy.lnk`），或对开始菜单同名 `.lnk` 设为只读，避免 Antigravity 客户端启动/更新时覆盖快捷方式。

## 已知边界

- Antigravity 官方内置 OAuth 凭据注入隧道类插件（如 `gdrive`）在 `language_server.exe` 内部使用底层 `dial tcp` 直连上游、不读取 `HTTP_PROXY`/`HTTPS_PROXY`；使用这类插件时可临时开启 TUN。
