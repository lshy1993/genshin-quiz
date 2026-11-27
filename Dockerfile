# --- 第一阶段：构建阶段 (Bun) ---
FROM oven/bun:1.3.12-alpine AS builder
WORKDIR /app
COPY package.json bun.lockb ./
RUN bun install

ARG VITE_API_URL
ENV VITE_API_URL=$VITE_API_URL
# 构建版本号；留空时 Vite 自动使用构建时间戳
ARG VITE_BUILD_VERSION=
ENV VITE_BUILD_VERSION=$VITE_BUILD_VERSION
# Sentry 浏览器 DSN；构建时内联进前端包（DSN 属于公开配置）
ARG VITE_SENTRY_DSN=
ENV VITE_SENTRY_DSN=$VITE_SENTRY_DSN
ARG VITE_SENTRY_TRACES_SAMPLE_RATE=
ENV VITE_SENTRY_TRACES_SAMPLE_RATE=$VITE_SENTRY_TRACES_SAMPLE_RATE

COPY . .
# RUN bun run build:api && bun run build
RUN sed "/return import/c\return import('../vite/dist/node/cli.js')" -i node_modules/.bin/vite && \
    bun run build

# --- 第二阶段：运行阶段 (Nginx) ---
FROM nginx:alpine

ARG VITE_API_URL
ENV VITE_API_URL=$VITE_API_URL
ARG AUTH_API_URL=http://auth-service:8081
ENV AUTH_API_URL=$AUTH_API_URL
# 构建版本号；留空时 Vite 自动使用构建时间戳
ARG VITE_BUILD_VERSION=
ENV VITE_BUILD_VERSION=$VITE_BUILD_VERSION

# 1. 拷贝静态文件
COPY --from=builder /app/dist /usr/share/nginx/html
COPY default.conf.template /etc/nginx/conf.d/default.conf.template

# 2. 安装 envsubst，用于在容器启动时替换 VITE_API_URL / AUTH_API_URL
RUN apk add --no-cache gettext

# 3. 声明与 Vite 开发服务器一致的端口
EXPOSE 3000

ENTRYPOINT ["sh", "-c", "envsubst '$VITE_API_URL $AUTH_API_URL' < /etc/nginx/conf.d/default.conf.template > /etc/nginx/conf.d/default.conf && exec nginx -g 'daemon off;'" ]
