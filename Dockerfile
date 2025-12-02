FROM node:18-alpine3.17

WORKDIR /quickchart

# Update package index first, then install dependencies
RUN apk update && apk upgrade
RUN apk add --no-cache --virtual .build-deps git build-base g++ python3
RUN apk add --no-cache --virtual .npm-deps cairo-dev pango-dev libjpeg-turbo-dev librsvg-dev
RUN apk add --no-cache --virtual .fonts libmount ttf-dejavu ttf-droid ttf-freefont ttf-liberation font-noto font-noto-emoji fontconfig
RUN apk add --no-cache --repository https://dl-cdn.alpinelinux.org/alpine/edge/community font-wqy-zenhei
RUN apk add --no-cache libimagequant-dev
RUN apk add --no-cache vips-dev
RUN apk add --no-cache --virtual .runtime-deps graphviz

# Install pnpm temporarily for dependency installation
RUN npm install -g pnpm

COPY package*.json .
COPY pnpm-lock.yaml .
# Install ALL dependencies - canvas requires native compilation
RUN pnpm install --frozen-lockfile
# Canvas MUST be built - pnpm may skip it, so rebuild explicitly
# Use npm rebuild in canvas directory (works better than pnpm rebuild for native modules)
RUN if [ -d "node_modules/.pnpm/canvas@2.9.3/node_modules/canvas" ]; then \
    cd node_modules/.pnpm/canvas@2.9.3/node_modules/canvas && \
    npm rebuild; \
    fi

# Remove build dependencies and pnpm (not needed at runtime)
RUN apk del .build-deps && \
    npm uninstall -g pnpm && \
    rm -rf /var/cache/apk/* && \
    rm -rf /tmp/*

# Create non-root user for security
RUN addgroup -g 1001 -S nodejs && \
    adduser -S nodejs -u 1001

COPY *.js ./
COPY lib/*.js lib/
COPY LICENSE .

# Change ownership to non-root user
RUN chown -R nodejs:nodejs /quickchart

ENV NODE_ENV production

# Switch to non-root user
USER nodejs

EXPOSE 3400

# Add health check (uses /healthcheck endpoint from the app)
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD node -e "require('http').get('http://localhost:3400/healthcheck', (r) => {process.exit(r.statusCode === 200 ? 0 : 1)})" || exit 1

ENTRYPOINT ["node", "--max-http-header-size=65536", "index.js"]
