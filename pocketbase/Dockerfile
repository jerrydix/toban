# Backend and web app in one image. .github/workflows/server.yml builds and
# tests it. By hand, from the top folder of this repo:
#   tool/build_web.sh
#   docker build -f pocketbase/Dockerfile -t ghcr.io/jerrydix/chores:local .

FROM golang:1.27-alpine AS build
RUN apk add --no-cache bash
COPY pocketbase/build.sh /pocketbase/
COPY pocketbase/server /pocketbase/server
RUN /pocketbase/build.sh && mkdir /data

FROM alpine:3.25
LABEL org.opencontainers.image.source=https://github.com/jerrydix/toban
COPY --from=build /pocketbase/bin/pocketbase /usr/local/bin/
COPY pocketbase/pb_migrations /app/pb_migrations
COPY pocketbase/pb_hooks /app/pb_hooks
COPY build/web /app/web
ENV WEB_DIR=/app/web
# Belongs to the user below, and so does a new volume mounted over it.
COPY --from=build --chown=1000:1000 /data /data
VOLUME /data
USER 1000:1000
EXPOSE 8090
HEALTHCHECK --start-period=30s --start-interval=1s \
  CMD wget -qO /dev/null http://127.0.0.1:8090/api/health
CMD ["pocketbase", "serve", "--http=0.0.0.0:8090", "--dir=/data", \
     "--migrationsDir=/app/pb_migrations", "--hooksDir=/app/pb_hooks", \
     "--automigrate=false", "--hooksWatch=false"]
