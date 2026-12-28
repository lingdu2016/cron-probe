# nibrun-cloudflare-launcher

把多个自托管服务打包进一个镜像,由启动器按需启动:访问时启动,闲置后停止,内存不够时停掉最久没用的项目。外部访问经 Cloudflare Worker 转发,监听端口 `58091`。

## 内置项目

固定写在 `config__projects.json` 和 `Dockerfile` 里,不需要其他配置文件。

| 项目 | 用途 | 内存预算 |
|---|---|---|
| slash | 短链接和书签,方便跳转各项目 | 60 MB |
| filebrowser | 查看和管理数据文件 | 90 MB |

`rclone` 也是内置的,目前已停用(本平台有持久存储)。内置项目合计 150 MB,总上限 230 MB。

## 可选项目

只有仓库里存在对应的 `config__apps__<项目名>.json`,构建时才会安装。删掉文件或设 `"enabled": false`,重新构建后就不包含它。

| 项目 | 用途 | 配置文件 | 内存预算 | 需要的环境变量 |
|---|---|---|---|---|
| anylisten | 音乐播放服务 | `config__apps__anylisten.json` | 120 MB | `ANYLISTEN_HOST`、`ADMIN_PASSWORD` |

加上 anylisten 后合计 270 MB,超过总上限。放不下时启动器会停掉最久没用的项目;如果其他项目都在使用中,会提示稍后再试。

## 目录结构

仓库文件名中的 `__` 代表文件夹,构建时自动还原。

| 文件 | 说明 |
|---|---|
| `Dockerfile` | 镜像构建 |
| `versions.env` | filebrowser、rclone、Slash 的版本 |
| `config__projects.json` | 全局限制和内置项目 |
| `config__apps__*.json` | 单独添加的项目 |
| `scripts__merge.sh` | 把单独的项目配置合并进主配置 |
| `scripts__install.sh` | 构建时下载安装单独添加的项目 |
| `launcher__*` | 启动器源码(Go) |
| `.github/workflows/deploy.yml` | 构建并推送镜像 |

## 环境变量

| 变量 | 必填 | 说明 |
|---|---|---|
| `PROXY_KEY` | 是 | 至少 16 位,与 Cloudflare Worker 一致 |
| `SLASH_HOST` | 是 | Slash 的域名 |
| `FILES_HOST` | 是 | File Browser 的域名 |
| `ANYLISTEN_HOST` | 添加 anylisten 时必填 | AnyListen 的域名 |
| `ADMIN_PASSWORD` | 是 | 至少 8 位 |
| `ADMIN_USERNAME` | 否 | 默认 `admin` |

域名只填域名本身,不带 `https://`,每个项目的域名不能相同。

## 构建与部署

1. 提交代码到 `main` 分支(或手动运行工作流),GitHub Actions 会构建镜像。
2. 镜像推送到 `ghcr.io/<用户名>/<仓库名>:latest`(全部小写)。
3. 在部署平台手动更新镜像,并为 `/app/data` 挂载持久存储。

Docker Hub 的 `DOCKERHUB_USERNAME`、`DOCKERHUB_TOKEN` 是可选的 Secrets,用于避免拉取限流。

## 添加新项目

1. 新建 `config__apps__<项目名>.json`,项目名只能用小写字母、数字、`-` 和 `_`。
2. 在部署平台添加 `<项目名大写>_HOST`(`-` 换成 `_`)。
3. 在 Cloudflare Worker 添加同一个域名。
4. 提交并重新部署。

示例(版本和地址请换成实际值):

```jsonc
// 注释必须单独占一行
{
  "url": "https://example.com/myapp-linux-amd64",
  "sha256": "",
  "memoryMB": 60,
  "env": {
    "LISTEN_ADDR": "127.0.0.1:${PORT}",
    "DATA_DIR": "${DATA}/myapp"
  }
}
```

监听地址和数据目录的变量名因项目而异,以项目文档为准。

- `url` 和 `image` 二选一;用 `image` 或压缩包时必须填 `path`。
- `memoryMB` 必填。
- Node 项目用 `node` 填入口文件。
- 可用字段:`url`、`image`、`path`、`sha256`、`node`、`args`、`memoryMB`、`env`、`requireEnv`、`enabled`、`port`、`hostEnv`、`route`、`routes`、`bin`、`workdir`、`envPrefix`、`originOnlyEnv`、`ignore`、`ignoreRegex`、`wake`、`wakeWithAuth`、`postStart`、`dirs`、`symlinks`、`templates`、`files`、`cron`。
- `templates` 引用的模板文件需放在仓库里,文件名以 `config__` 开头。

## 控制构建哪些项目

- 可选项目:在它的 `config__apps__*.json` 里设 `"enabled": false`,就不会下载和打包。
- 内置项目:`"enabled": false` 只是不运行,程序仍会打进镜像;要彻底去掉,需要同时修改 `Dockerfile`。

## 升级

- filebrowser、rclone、Slash:改 `versions.env`。
- 可选项目:改各自 `config__apps__*.json` 里的 `url`、`sha256` 或 `image`。

## 数据与备份

数据保存在 `/app/data`,共享文件在 `/app/data/files`。本部署依靠持久存储,没有自动备份,重要数据请另行保存。

如果换到没有持久存储的平台:

- 启动器只带备份功能,**没有自动恢复**,需要另外实现。
- 启用 `rclone` 后,默认备份到 Koofr,设置在 `data/rclone/backup.conf`。
- 备份通知默认发给同一启动器内的 ntfy。没有本地 ntfy 时,设 `notify = no`,或修改 `notifyBackup` 函数。
