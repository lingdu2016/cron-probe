# 版本默认值:平台直接拉仓库构建时使用;GitHub Actions 会用 versions.env 覆盖
ARG SLASH_IMAGE=yourselfhosted/slash:latest
FROM ${SLASH_IMAGE} AS slash

# 仓库里文件名中的 "__" 代表文件夹
FROM alpine:3.22 AS restore
WORKDIR /in
COPY *__* apps.list ./
RUN mkdir -p /out && for f in *__*; do \
      dest="/out/$(printf '%s' "$f" | sed 's#__#/#g')"; \
      mkdir -p "$(dirname "$dest")"; cp "$f" "$dest"; \
    done && cp apps.list /out/apps.list

FROM golang:1.25-alpine AS launcher
WORKDIR /src
COPY --from=restore /out/launcher/ .
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/launcher .

FROM alpine:3.22 AS apps
RUN apk add --no-cache curl unzip
ARG FILEBROWSER_VERSION=v2.1.0-stable
ARG RCLONE_VERSION=v1.76.1
RUN set -eux; \
    : "${FILEBROWSER_VERSION:?}" "${RCLONE_VERSION:?}"; \
    mkdir -p /apps/filebrowser /apps/rclone; \
    curl -fSL -o /apps/filebrowser/filebrowser \
      "https://github.com/gtsteffaniak/filebrowser/releases/download/${FILEBROWSER_VERSION}/linux-amd64-filebrowser"; \
    archive="rclone-${RCLONE_VERSION}-linux-amd64.zip"; \
    curl -fSL -o "/tmp/${archive}" "https://downloads.rclone.org/${RCLONE_VERSION}/${archive}"; \
    curl -fSL -o /tmp/SHA256SUMS "https://downloads.rclone.org/${RCLONE_VERSION}/SHA256SUMS"; \
    (cd /tmp && grep " ${archive}$" SHA256SUMS | sha256sum -c -); \
    unzip -q "/tmp/${archive}" -d /tmp/r; \
    install -m 0755 /tmp/r/*/rclone /apps/rclone/rclone; \
    chmod +x /apps/filebrowser/filebrowser

# 按 config 里的 install 字段安装项目
RUN apk add --no-cache jq tar xz && \
    curl -fSL "https://github.com/google/go-containerregistry/releases/download/v0.20.6/go-containerregistry_Linux_x86_64.tar.gz" \
      | tar -xz -C /usr/local/bin crane
COPY --from=restore /out/config /tmp/config
COPY --from=restore /out/scripts /tmp/scripts
COPY --from=restore /out/apps.list /tmp/apps.list
RUN sh /tmp/scripts/merge.sh /tmp/config/projects.json /tmp/config/apps /tmp/merged.json /tmp/apps.list && \
    sh /tmp/scripts/install.sh /tmp/merged.json /apps

# 最终镜像:完整 alpine(带 shell 和 apk)。nodejs 供 any-listen 使用
# 以后某个项目缺系统库,加在下面的 apk add 里
FROM alpine:3.22
RUN apk add --no-cache nodejs icu-data-full tzdata ca-certificates libstdc++
COPY --from=apps /apps /app/apps
COPY --from=slash /usr/local/slash/slash /app/apps/slash/slash
COPY --from=launcher /out/launcher /app/launcher/launcher
COPY --from=restore /out/config /app/config
COPY --from=apps /tmp/merged.json /app/config/projects.json
# 构建时自检
RUN set -eux; mkdir -p /app/data; \
    /app/apps/slash/slash --help > /dev/null; \
    node --version; \
    /app/apps/rclone/rclone version; \
    /app/launcher/launcher -check

WORKDIR /app
VOLUME /app/data
EXPOSE 58091
ENTRYPOINT ["/app/launcher/launcher"]
