# nibrun-cloudflare-launcher

把多个自托管服务打包进一个镜像,由启动器按需启动:访问时启动,闲置后停止,内存不够时停掉最久没用的项目。外部访问经 Cloudflare Worker 转发,监听端口 `58091`。

## 构建记录

每次构建成功后自动加一行,最新的在最上面。点版本号看详情。标记之间的内容不要手动修改。

<!-- builds:start -->
| 版本号 | 包含的项目 | 镜像地址 |
|---|---|---|
| [20261231-e79ff5c](https://github.com/lingdu2016/cron-probe/releases/tag/20261231-e79ff5c) | slash、filebrowser、anylisten、workjilu、opentodo | `ghcr.io/lingdu2016/cron-probe:sha-e79ff5c` |
| [20261229-50bdfb8](https://github.com/lingdu2016/cron-probe/releases/tag/20261229-50bdfb8) | slash、filebrowser、anylisten、workjilu、opentodo | `ghcr.io/lingdu2016/cron-probe:sha-50bdfb8` |
| [20261229-7c9d5da](https://github.com/lingdu2016/cron-probe/releases/tag/20261229-7c9d5da) | slash、filebrowser、anylisten、workjilu | `ghcr.io/lingdu2016/cron-probe:sha-7c9d5da` |
| [20261229-c44cdb1](https://github.com/lingdu2016/cron-probe/releases/tag/20261229-c44cdb1) | slash、filebrowser、anylisten | `ghcr.io/lingdu2016/cron-probe:sha-c44cdb1` |
| [20261229-34ea16c](https://github.com/lingdu2016/cron-probe/releases/tag/20261229-34ea16c) | slash、filebrowser | `ghcr.io/lingdu2016/cron-probe:sha-34ea16c` |
<!-- builds:end -->

## 运行说明

- 最终镜像是 `alpine`,带 shell 和 `apk`。为 glibc 编译的程序可能无法运行,优先选静态或 musl 版本。
- 定时任务由启动器内置执行(UTC),不依赖系统 cron。实例停止或休眠期间错过的任务不补跑。
- 健康检查路径:`/healthz`(直接访问平台地址时返回 200)。
- 外部访问仍需经过带 `PROXY_KEY` 的 Cloudflare Worker。

## 内置项目

固定写在 `config__projects.json` 和 `Dockerfile` 里,不需要其他配置文件。

| 项目 | 用途 | 内存预算 |
|---|---|---|
| slash | 短链接和书签,方便跳转各项目 | 60 MB |
| filebrowser | 查看和管理数据文件 | 90 MB |

`rclone` 也是内置的,目前已停用(本平台有持久存储)。内置项目合计 150 MB,总上限 400 MB。slash 设为常驻。

## 可选项目

只有仓库里存在对应的 `config__apps__<项目名>.json`,构建时才会安装。在 `apps.list` 里设为 `false`,重新构建后就不包含它。

| 项目 | 用途 | 配置文件 | 内存预算 | 需要的环境变量 |
|---|---|---|---|---|
| anylisten | 音乐播放服务 | `config__apps__anylisten.json` | 120 MB | `ANYLISTEN_HOST`、`ADMIN_PASSWORD` |

加上 anylisten 后合计 270 MB。

## 目录结构

仓库文件名中的 `__` 代表文件夹,构建时自动还原。

| 文件 | 说明 |
|---|---|
| `Dockerfile` | 镜像构建 |
| `versions.env` | filebrowser、rclone、Slash 的版本 |
| `apps.list` | 控制哪些可选项目打进镜像 |
| `config__projects.json` | 全局限制和内置项目 |
| `config__apps__*.json` | 单独添加的项目 |
| `scripts__merge.sh` | 把单独的项目配置合并进主配置 |
| `scripts__install.sh` | 构建时下载安装单独添加的项目 |
| `launcher__*` | 启动器源码(Go) |
| `.github/workflows/deploy.yml` | 构建并推送镜像,记录每次构建 |

## 环境变量

| 变量 | 必填 | 说明 |
|---|---|---|
| `PROXY_KEY` | 是 | 至少 16 位,与 Cloudflare Worker 一致 |
| `SLASH_HOST` | 是 | Slash 的域名 |
| `FILES_HOST` | 是 | File Browser 的域名 |
| `ANYLISTEN_HOST` | 添加 anylisten 时必填 | AnyListen 的域名 |
| `ADMIN_PASSWORD` | 是 | 至少 8 位 |
| `ADMIN_USERNAME` | 否 | 默认 `admin` |
| `TOTAL_MB` | 否 | 覆盖内存上限 `totalMB`,小内存平台可设小一些 |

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
4. 提交,工作流会登记到 `apps.list` 并构建,再到平台部署。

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
- 可用字段:`url`、`image`、`path`、`sha256`、`node`、`args`、`memoryMB`、`env`、`requireEnv`、`enabled`、`port`、`hostEnv`、`route`、`routes`、`bin`、`workdir`、`envPrefix`、`originOnlyEnv`、`ignore`、`ignoreRegex`、`wake`、`wakeWithAuth`、`postStart`、`dirs`、`symlinks`、`templates`、`files`、`cron`、`sleep`、`idleSeconds`。
- `templates` 引用的模板文件需放在仓库里,文件名以 `config__` 开头。

## 休眠设置

内置和可选项目都能用,写在各自的项目配置里。

| 写法 | 效果 |
|---|---|
| 都不写 | 按全局 `idleSeconds` 休眠 |
| `"idleSeconds": 600` | 闲置 10 分钟后休眠 |
| `"sleep": false` | 常驻,不因闲置或内存被停,崩溃后自动拉起 |

同一组里有一个常驻,整组常驻;闲置时间取最长的。

## 控制构建哪些项目

可选项目由根目录的 `apps.list` 控制,改完提交会自动构建:

```
anylisten=true
opentodo=false
```

- 只认 `true` 和 `false`。清单顺序就是 Release 里的项目顺序。
- 新增 `config__apps__*.json` 时自动追加一行,默认值取文件里的 `enabled`;之后只看清单。
- 删掉项目文件,对应行自动删除。
- 不打包的项目不需要域名变量,持久盘里的数据保留。
- 打包的项目,部署前必须配好它的域名和密钥变量,否则启动器无法启动。
- 内置项目始终打进镜像;要去掉需要修改 `Dockerfile`。

## 升级

- filebrowser、rclone、Slash:改 `versions.env`。
- 可选项目:改各自 `config__apps__*.json` 里的 `url`、`sha256` 或 `image`。

## 数据与备份

数据保存在 `/app/data`,共享文件在 `/app/data/files`。本部署依靠持久存储,没有自动备份,重要数据请另行保存。

如果换到没有持久存储的平台:

- 启动器只带备份功能,**没有自动恢复**,需要另外实现。
- 启用 `rclone` 后,默认备份到 Koofr,设置在 `data/rclone/backup.conf`。
- 备份通知默认发给同一启动器内的 ntfy。没有本地 ntfy 时,设 `notify = no`,或修改 `notifyBackup` 函数。
