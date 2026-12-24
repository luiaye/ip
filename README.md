# IP 质量与解锁检测

一个 Bash 脚本，用来检测当前出口 IP 的质量、风险、流媒体与 AI 服务解锁情况，以及邮件连通性。

脚本版本：`v2026.12.23`

> 本仓库保存的是自用副本。原始项目：[Stance-git/ip-quality](https://github.com/Stance-git/ip-quality)

## 检测内容

- 基础信息：ASN、组织、网段归属与历史、坐标、城市、使用地与注册地、时区
- IP 属性：原生 / 广播、家宽 / 机房、Google 与 Meta 定位
- IP 类型：多源数据库给出的使用类型与公司类型
- 风险评分与风险因子：代理、Tor、VPN、服务器、滥用、机器人等标记
- 流媒体与 AI 服务解锁：Netflix、Disney+、YouTube、TikTok、Spotify、ChatGPT、Claude、Gemini 等，并按地区自动追加分区检测
- 邮件检测：25 端口出站、rDNS / FCrDNS、主流邮局直投、DNSBL 黑名单
- 双栈检测：IPv4 与 IPv6 分别出报告
- 报告输出：终端彩色报告、JSON、保存为 `.ansi` / `.json` / `.svg` / `.txt`，也可选择生成并上传 PNG 报告图

## 快速使用

直接运行：

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/luiaye/ip/main/ip.sh)
```

只测 IPv4：

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/luiaye/ip/main/ip.sh) -4
```

只测 IPv6：

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/luiaye/ip/main/ip.sh) -6
```

下载后运行：

```bash
curl -fsSL -o ip.sh https://raw.githubusercontent.com/luiaye/ip/main/ip.sh
bash ip.sh
```

## 常用参数

| 参数 | 说明 |
| --- | --- |
| `-4` | 仅测试 IPv4 |
| `-6` | 仅测试 IPv6 |
| `-f` | 报告中展示完整 IP 地址 |
| `-i <网卡或IP>` | 指定检测网卡或出口 IP |
| `-x <代理URL>` | 通过 HTTP / HTTPS / SOCKS5 代理检测，例如 `socks5://user:pass@host:port` |
| `-l cn` / `-l en` | 指定报告语言，默认中文 |
| `-E` | 英文报告 |
| `-R <地区>` | 地区流媒体分区：`auto`（默认）、`us`、`jp`、`tw`、`hk`、`sg`、`kr`、`gb`、`eu`、`au`、`cn`、`none` |
| `-S` | 跳过 25 端口与 DNSBL 邮件检测 |
| `-j` | 输出 JSON 结果 |
| `-o <文件>` | 保存报告到文件，支持 `.ansi` / `.json` / `.svg` / `.txt` |
| `--upload-img` | 生成报告图片并上传到第三方图床 |
| `-I` / `--no-img` | 关闭报告图片生成与上传（默认关闭） |
| `--allow-http` | 允许使用明文 HTTP 检测接口（ip-api.com） |
| `-y` | 自动安装缺失依赖 |
| `-n` | 跳过依赖检查 |
| `-h` | 显示帮助 |

## 示例

通过 SOCKS5 代理检测出口：

```bash
bash ip.sh -x socks5://user:pass@host:port
```

指定网卡、只测 IPv4，并保存 JSON 报告：

```bash
bash ip.sh -4 -i eth0 -o report.json
```

英文报告，跳过邮件检测：

```bash
bash ip.sh -E -S
```

## 依赖

- Bash 4.0 或更高版本
- 必需：`curl`、`jq`
- 建议：`dig`、`nc`、`openssl`，缺失时部分检测会降级或跳过

缺依赖时可以让脚本自动安装（需要 root 或 sudo）：

```bash
bash ip.sh -y
```

## 注意事项

- 检测会向多个第三方 IP 数据库和流媒体 / AI 服务发起请求，对方能看到被检测的出口 IP。
- 默认报告会隐藏部分 IP；使用 `-f` 才会展示完整 IP，分享报告前请自行确认。
- 报告图片上传默认关闭；只有加上 `--upload-img` 才会上传到第三方图床。
- 风险评分和 IP 类型来自各数据库的判定，不同库结论可能不一致，报告仅供参考。
- 邮件检测会尝试连接主流邮局的 25 端口；如果不需要，可以用 `-S` 跳过。
