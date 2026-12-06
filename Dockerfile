FROM node:20-bookworm-slim

# yt-dlp: готовый бинарник под архитектуру сервера (amd64 или arm64)
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl unzip \
 && rm -rf /var/lib/apt/lists/* \
 && ARCH="$(dpkg --print-architecture)" \
 && if [ "$ARCH" = "arm64" ]; then YT=yt-dlp_linux_aarch64; else YT=yt-dlp_linux; fi \
 && curl -fsSL "https://github.com/yt-dlp/yt-dlp/releases/latest/download/$YT" -o /usr/local/bin/yt-dlp \
 && chmod a+rx /usr/local/bin/yt-dlp

WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1

# Весь проект лежит одним файлом seans-server.zip — на GitHub с телефона достаточно загрузить три файла.
# Интерфейс (Next.js) и сервер собираются здесь же, при сборке образа: build-контейнер Render
# получает до 8 ГБ памяти независимо от тарифа, а в рабочий образ попадают только боевые зависимости.
COPY seans-server.zip /tmp/seans-server.zip
RUN unzip -q /tmp/seans-server.zip -d /tmp/src \
 && cp -a /tmp/src/seans-server/. /app/ \
 && rm -rf /tmp/src /tmp/seans-server.zip \
 && npm ci --no-audit --no-fund \
 && SKIP_TYPECHECK=1 NEXT_BUILD_CPUS=1 NODE_OPTIONS=--max-old-space-size=3072 npm run build \
 && npm prune --omit=dev \
 && rm -rf .next/cache deploy/next-build.tar.gz

# Куча Node ограничена: в бесплатном контейнере всего ~512 МБ на всё (включая yt-dlp)
ENV NODE_ENV=production \
    PORT=3000 \
    EXTRACT_CONCURRENCY=1 \
    NODE_OPTIONS=--max-old-space-size=320
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s \
  CMD node -e "fetch('http://127.0.0.1:'+(process.env.PORT||3000)+'/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["node", "dist-server/server/index.js"]
