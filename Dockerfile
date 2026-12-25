ARG SLASH_IMAGE
FROM ${SLASH_IMAGE} AS slash

# 仓库里文件名中的 "__" 代表文件夹
FROM alpine:3.22 AS restore
WORKDIR /in
COPY *__* ./
RUN mkdir -p /out && for f in *__*; do \
      dest="/out/$(printf '%s' "$f" | sed 's#__#/#g')"; \
      mkdir -p "$(dirname "$dest")"; cp "$f" "$dest"; \
    done

FROM golang:1.25-alpine AS launcher
WORKDIR /src
COPY --from=restore /out/launcher/ .
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/launcher .

FROM alpine:3.22 AS apps
RUN apk add --no-cache curl unzip
ARG NTFY_VERSION
ARG OPENTODO_VERSION
ARG RCLONE_VERSION
RUN set -eux; \
    : "${NTFY_VERSION:?}" "${OPENTODO_VERSION:?}" "${RCLONE_VERSION:?}"; \
    mkdir -p /apps/ntfy /apps/opentodo /apps/rclone; \
    curl -fSL "https://github.com/binwiederhier/ntfy/releases/download/${NTFY_VERSION}/ntfy_${NTFY_VERSION#v}_linux_amd64.tar.gz" \
      | tar xz -C /apps/ntfy --strip-components=1 ntfy_${NTFY_VERSION#v}_linux_amd64/ntfy; \
    curl -fSL -o /apps/opentodo/opentodo \
      "https://github.com/OpenTodoApp/OpenTodo/releases/download/${OPENTODO_VERSION}/opentodo-linux-amd64"; \
    archive="rclone-${RCLONE_VERSION}-linux-amd64.zip"; \
    curl -fSL -o "/tmp/${archive}" "https://downloads.rclone.org/${RCLONE_VERSION}/${archive}"; \
    curl -fSL -o /tmp/SHA256SUMS "https://downloads.rclone.org/${RCLONE_VERSION}/SHA256SUMS"; \
    (cd /tmp && grep " ${archive}$" SHA256SUMS | sha256sum -c -); \
    unzip -q "/tmp/${archive}" -d /tmp/r; \
    install -m 0755 /tmp/r/*/rclone /apps/rclone/rclone; \
    chmod +x /apps/ntfy/ntfy /apps/opentodo/opentodo

FROM alpine:3.22 AS runtime
RUN apk add --no-cache ca-certificates tzdata && \
    mkdir -p /rootfs/lib /rootfs/usr/share /rootfs/etc /rootfs/tmp && \
    chmod 1777 /rootfs/tmp && \
    cp /lib/ld-musl-x86_64.so.1 /rootfs/lib/ && \
    cp -a /usr/share/zoneinfo /rootfs/usr/share/ && \
    cp -a /etc/ssl /rootfs/etc/

# 在只含最终文件的空环境里检查
FROM alpine:3.22 AS isolated
COPY --from=runtime /rootfs/ /newroot/
COPY --from=apps /apps /newroot/app/apps
COPY --from=slash /usr/local/slash/slash /newroot/app/apps/slash/slash
COPY --from=launcher /out/launcher /newroot/app/launcher/launcher
COPY --from=restore /out/config /newroot/app/config
RUN set -eux; mkdir -p /newroot/app/data; \
    chroot /newroot /app/apps/ntfy/ntfy --help > /dev/null; \
    chroot /newroot /app/apps/slash/slash --help > /dev/null; \
    chroot /newroot /app/apps/rclone/rclone version; \
    chroot /newroot /app/launcher/launcher -check

# 不放 busybox 等工具,crontab 由 nibrun 基础环境提供
FROM scratch
COPY --from=isolated /newroot/ /
ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
WORKDIR /app
VOLUME /app/data
EXPOSE 58091
ENTRYPOINT ["/app/launcher/launcher"]
