# Backend and web app in one image. .github/workflows/server.yml builds and
# tests it. By hand, from the top folder of this repo:
#   flutter build web --wasm
#   docker build -f pocketbase/Dockerfile -t ghcr.io/jerrydix/chores:local .

FROM alpine:3.25 AS download
RUN apk add --no-cache bash curl perl-utils unzip
COPY pocketbase/fetch.sh /pocketbase/
RUN /pocketbase/fetch.sh && mkdir /data

FROM alpine:3.25
LABEL org.opencontainers.image.source=https://github.com/jerrydix/chores
COPY --from=download /pocketbase/bin/pocketbase /usr/local/bin/
COPY pocketbase/pb_migrations /app/pb_migrations
COPY pocketbase/pb_hooks /app/pb_hooks
COPY build/web /app/web
ENV WEB_DIR=/app/web
# Belongs to the user below, and so does a new volume mounted over it.
COPY --from=download --chown=1000:1000 /data /data
VOLUME /data
USER 1000:1000
EXPOSE 8090
HEALTHCHECK --start-period=30s --start-interval=1s \
  CMD wget -qO /dev/null http://127.0.0.1:8090/api/health
CMD ["pocketbase", "serve", "--http=0.0.0.0:8090", "--dir=/data", \
     "--migrationsDir=/app/pb_migrations", "--hooksDir=/app/pb_hooks", \
     "--automigrate=false", "--hooksWatch=false"]
