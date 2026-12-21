FROM debian:bookworm-slim AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    libfontconfig1 \
    unzip \
    && rm -rf /var/lib/apt/lists/*

ARG GODOT_TAG=4.8-stable
RUN curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_TAG}/Godot_v${GODOT_TAG}_linux.x86_64.zip" -o /tmp/godot.zip \
    && unzip -o /tmp/godot.zip -d /usr/local/bin \
    && mv /usr/local/bin/Godot_v${GODOT_TAG}_linux.x86_64 /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm -f /tmp/godot.zip \
    && curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_TAG}/Godot_v${GODOT_TAG}_export_templates.tpz" -o /tmp/templates.tpz \
    && mkdir -p /root/.local/share/godot/export_templates/4.8.stable \
    && unzip -o /tmp/templates.tpz 'templates/web_*' -d /tmp/tpl \
    && mv /tmp/tpl/templates/* /root/.local/share/godot/export_templates/4.8.stable/ \
    && rm -rf /tmp/templates.tpz /tmp/tpl

WORKDIR /app

COPY . .

ENV XDG_RUNTIME_DIR=/tmp

RUN mkdir -p dist/Web
RUN godot --headless --export-release "Web" dist/Web/index.html && cp public/privacy.html dist/Web/privacy.html && cp public/404.html dist/Web/404.html

FROM nginx:alpine AS runner

ARG VERSION=1.1.3

ENV APP_VERSION=$VERSION

COPY ./nginx.conf /etc/nginx/nginx.conf

COPY --from=builder /app/dist/Web/ /usr/share/nginx/html/

EXPOSE 8080
