# syntax=docker/dockerfile:1.7

FROM nginxinc/nginx-unprivileged:stable-alpine

# Official nginx entrypoint (20-envsubst-on-templates.sh) automatically renders
# /etc/nginx/templates/default.conf.template -> /etc/nginx/conf.d/default.conf
COPY --chown=101:101 nginx.conf /etc/nginx/templates/default.conf.template
COPY --chown=101:101 index.html app.js styles.css /usr/share/nginx/html/

ENV WEB_INTERNAL_PORT=8280 \
    BACKEND_SCHEME=http \
    BACKEND_HOST=silah-backend \
    BACKEND_INTERNAL_PORT=8281 \
    NGINX_RESOLVER=127.0.0.11 \
    SILAH_API_BASE_URL=/v1

EXPOSE 8280

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD ["sh", "-c", "wget -q -O /dev/null \"http://127.0.0.1:${WEB_INTERNAL_PORT:-8280}/healthz\""]
