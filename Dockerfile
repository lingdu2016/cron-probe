FROM alpine:3.22
RUN apk add --no-cache ca-certificates
WORKDIR /app
COPY cron-probe /app/cron-probe
EXPOSE 8080
ENTRYPOINT ["/app/cron-probe"]
