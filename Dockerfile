# Stage 1: Build the Next.js static export
FROM node:22-alpine AS builder
WORKDIR /app

# Install pnpm
ENV CI=true
# pnpm 锁版本（和生成 pnpm-lock.yaml 的版本一致），不随构建时间漂移
RUN corepack enable && corepack prepare pnpm@11.2.2 --activate

# Dependencies layer (cached unless package.json changes)
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

# Source + build
COPY . .
RUN pnpm build

# Restructure HTML for clean URLs
RUN cd out \
  && for page in privacy terms cookies; do \
       rm -rf "$page" && mkdir -p "$page" && mv "$page.html" "$page/index.html"; \
     done \
  && rm -rf _not-found && mkdir -p _not-found \
  && (mv 404.html _not-found/index.html 2>/dev/null || true) \
  && (mv _not-found.html _not-found/index.html 2>/dev/null || true)

# Stage 2: Serve with nginx（stable 线 slim 版：不带 njs / xslt / geoip 等用不到的模块和依赖库）
FROM nginx:1.30.8-alpine3.24-slim
# 系统安全更新。引用 APP_BUILT_AT：发布门禁 build.sh 每次传新的构建时间，这一层就不会被构建缓存复用
# （只写 apk upgrade 时，基础镜像没变这一层会原样复用，新出的安全更新进不来；OZON 2026-11-29 踩过）。
ARG APP_BUILT_AT=""
RUN echo "安全更新刷新：${APP_BUILT_AT}" && apk upgrade --no-cache
COPY --from=builder /app/out /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY nginx-security-headers.conf /etc/nginx/snippets/security-headers.conf
EXPOSE 80
