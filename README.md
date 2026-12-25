# Slash + ntfy + OpenTodo 单应用部署

浏览器 → 项目域名(Cloudflare Worker)→ 平台唯一链接 → Go 启动器 → 127.0.0.1:端口

下面用 aaa.comz 代表平台链接,example.com 代表你的域名。

## 一、构建镜像
1. 建议新建一个 GitHub 仓库,把压缩包里的全部内容传到仓库根目录(包括隐藏的 .github 文件夹;
   网页传不上时用 Add file → Create new file,文件名输入 .github/workflows/docker.yml)。
2. 如果原 versions.env 里固定过 SLASH_IMAGE,沿用原值。
3. 推送到 main 后,在 Actions 里等构建完成,摘要页会显示 ghcr.io/用户名/仓库名@sha256:…
4. 仓库或镜像为私有时,在 nibrun 配置拉取凭证,或把 Package 设为 Public。

## 二、nibrun 设置
| 字段 | 值 |
|---|---|
| Image reference | 上一步的 ghcr.io/…@sha256:… |
| Program | /app/launcher/launcher |
| Working directory | /app |
| HTTP port | 58091 |
| HTTP access | Public |

环境变量:

| 变量 | 说明 |
|---|---|
| PROXY_KEY | 随机长字符串(至少 16 位,可用 `openssl rand -hex 32`),与 Worker 相同 |
| SLASH_HOST | slash.example.com(只填域名,不带 https://) |
| NTFY_HOST | ntfy.example.com |
| TODO_HOST | todo.example.com |
| ADMIN_PASSWORD | ntfy 管理员密码,至少 8 位(用户名默认 admin) |
| OPENTODO_SETUP_TOKEN | 创建 OpenTodo 首个账号时填写,至少 12 位 |
| RCLONE_KOOFR_USER / RCLONE_KOOFR_PASSWORD_PLAIN | 可选,每日备份到 Koofr 用 |

不需要备份:把 config__projects.json 里 rclone 的 enabled 改成 false。

## 三、Cloudflare(二选一)
域名须已托管在 Cloudflare。三个子域名如果已有 DNS 记录,先删除。

### 方法 A:网页操作
1. Workers & Pages → Create → 从 Hello World 模板创建 → Deploy。
2. Edit code,用 worker/worker.js 的内容整个替换 → Deploy。
3. Settings → Variables and Secrets:
   - ORIGIN(Text)= https://aaa.comz
   - PROXY_KEY(Secret)= 与 nibrun 相同
4. Settings → Domains & Routes → Add → Custom domain,依次添加三个子域名。
5. 同一页面关闭 workers.dev 地址。

### 方法 B:命令行
先修改 worker/wrangler.toml 里的三个域名和 ORIGIN,然后:

    cd worker
    npx wrangler login
    npx wrangler deploy
    npx wrangler secret put PROXY_KEY

## 四、验证(按顺序)
1. 打开 https://ntfy.example.com/__gw/ping
   应显示 `ok host="ntfy.example.com" known=true`。另两个域名同样检查。
2. 打开三个项目,立即完成账号设置:
   - Slash:注册第一个账号(公开地址,别拖延)
   - ntfy:admin + ADMIN_PASSWORD
   - OpenTodo:注册首个账号,填 OPENTODO_SETUP_TOKEN
3. 等应用休眠后直接访问项目域名,确认能唤醒。
4. https://aaa.comz/slash、/ntfy、/todo 会跳到对应域名。
5. 手机 ntfy 客户端的服务器地址改成 https://ntfy.example.com。

## 常见问题
| 现象 | 检查 |
|---|---|
| ping 显示 404 Not Found | 两边 PROXY_KEY 不一致,或平台没有传递自定义请求头 |
| known=false | *_HOST 与访问的域名不一致 |
| 打不开、522/502 类错误 | ORIGIN 是否正确;平台是否拦截 Worker 请求 |
| “启动中”一直刷新或启动失败 | 看 nibrun 日志 |
| “内存不足,请刷新页面” | 内存保护:刷新当前页面,会停掉闲置最久的项目 |

## 行为说明
- 项目闲置 4 分钟停止,合计内存预算 230 MB,见 config__projects.json 的 limits。
- ntfy 订阅长连接和 OpenTodo 实时同步连接不算活动;休眠期间客户端收不到推送。
- 开着的页面或客户端定期请求时,应用可能一直不休眠。
- 上传大小和请求次数受 Cloudflare Workers 套餐限制。
- 本版本只含这三个项目。在原应用上直接替换时,其他项目会下线(/app/data 里的数据不会被删除);
  Slash、ntfy 沿用原数据目录。替换前请先备份。

## 验证范围
已测(本地 Cloudflare Worker 运行时 + 启动器 + ntfy 2.39.0 + OpenTodo 1.28.0):
域名分流、按需启动、闲置停止与重启、ntfy 发布/读取/WebSocket、OpenTodo 注册/登录/实时同步、快捷跳转、无密钥请求被拒。
未测:真实的 Slash(用替身程序测的)、Docker 镜像构建、nibrun 平台、浏览器页面操作。
