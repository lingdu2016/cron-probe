FROM scratch

COPY cron-probe /app/cron-probe

WORKDIR /app

EXPOSE 8080

ENTRYPOINT ["/app/cron-probe"]
