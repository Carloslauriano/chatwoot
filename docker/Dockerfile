# syntax=docker/dockerfile:1
# pre-build stage
FROM node:24.22.1-alpine AS node

# npm and corepack are only needed to build assets and to install pnpm in
# non-production images; production only runs the node binary
FROM node AS node-modules
ARG RAILS_ENV=production
RUN if [ "$RAILS_ENV" = "production" ]; then \
  rm -rf /usr/local/lib/node_modules/* \
  && rm -f /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack; \
  fi

FROM ruby:3.4.13-alpine3.23 AS pre-builder

ARG NODE_VERSION="24.22.1"
ARG PNPM_VERSION="10.2.0"
ENV NODE_VERSION=${NODE_VERSION}
ENV PNPM_VERSION=${PNPM_VERSION}

# ARG default to production settings
# For development docker-compose file overrides ARGS
ARG BUNDLE_WITHOUT="development:test"
ENV BUNDLE_WITHOUT=${BUNDLE_WITHOUT}
ENV BUNDLER_VERSION=2.5.16

ARG RAILS_SERVE_STATIC_FILES=true
ENV RAILS_SERVE_STATIC_FILES=${RAILS_SERVE_STATIC_FILES}

ARG RAILS_ENV=production
ENV RAILS_ENV=${RAILS_ENV}

ARG NODE_OPTIONS="--max-old-space-size=4096 --openssl-legacy-provider"
ENV NODE_OPTIONS=${NODE_OPTIONS}

ARG GIT_SHA

ENV BUNDLE_PATH="/gems"

# natively compile grpc and protobuf to support alpine musl (dialogflow-docker workflow)
# https://github.com/googleapis/google-cloud-ruby/issues/13306
# adding xz as nokogiri was failing to build libxml
# https://github.com/chatwoot/chatwoot/issues/4045
RUN --mount=type=cache,target=/var/cache/apk,sharing=locked \
  apk update && apk add \
  openssl \
  tar \
  build-base \
  musl \
  ruby-full \
  ruby-dev \
  gcc \
  make \
  musl-dev \
  openssl-dev \
  g++ \
  linux-headers \
  tzdata \
  postgresql-dev \
  postgresql-client \
  git \
  curl \
  xz \
  vips \
  && mkdir -p /var/app \
  && gem install bundler -v "$BUNDLER_VERSION"

COPY --from=node --link /usr/local/bin/node /usr/local/bin/
COPY --from=node --link /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
  && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

RUN npm install -g pnpm@${PNPM_VERSION}

RUN echo 'export PNPM_HOME="/root/.local/share/pnpm"' >> /root/.shrc \
  && echo 'export PATH="$PNPM_HOME:$PATH"' >> /root/.shrc \
  && export PNPM_HOME="/root/.local/share/pnpm" \
  && export PATH="$PNPM_HOME:$PATH" \
  && pnpm --version

# Persist the environment variables in Docker
ENV PNPM_HOME="/root/.local/share/pnpm"
ENV PATH="$PNPM_HOME:$PATH"

WORKDIR /app

# Heavy native gems get their own layer so a Gemfile change doesn't recompile them.
# Keep these versions in sync with Gemfile.lock (grpc, google-protobuf, nokogiri).
RUN --mount=type=cache,target=/gems/ruby/3.4.0/cache \
  MAKEFLAGS="-j$(nproc)" gem install --no-document --platform ruby \
  --install-dir /gems/ruby/3.4.0 \
  grpc:1.72.0 google-protobuf:3.25.7 nokogiri:1.19.4

COPY Gemfile Gemfile.lock ./

RUN bundle config set --local force_ruby_platform true

# Do not install development or test gems in production
RUN --mount=type=cache,target=/gems/ruby/3.4.0/cache \
  export MAKEFLAGS="-j$(nproc)"; \
  if [ "$RAILS_ENV" = "production" ]; then \
  bundle config set without 'development test'; bundle install -j "$(nproc)" -r 3; \
  else bundle install -j "$(nproc)" -r 3; \
  fi

COPY package.json pnpm-lock.yaml ./
RUN --mount=type=cache,target=/root/.local/share/pnpm/store pnpm i

COPY . /app

# creating a log directory so that image wont fail when RAILS_LOG_TO_STDOUT is false
# https://github.com/chatwoot/chatwoot/issues/701
RUN mkdir -p /app/log

# generate production assets if production environment
RUN if [ "$RAILS_ENV" = "production" ]; then \
  SECRET_KEY_BASE=precompile_placeholder RAILS_LOG_TO_STDOUT=enabled bundle exec rake assets:precompile \
  && rm -rf spec tests node_modules tmp/cache; \
  fi

# Generate .git_sha file with current commit hash
RUN echo "${GIT_SHA}" > /app/.git_sha

# Remove unnecessary files
RUN find /gems/ruby/3.4.0/gems/ \( -name "*.c" -o -name "*.o" \) -delete \
  && rm .gitignore

# final build stage
FROM ruby:3.4.13-alpine3.23

ARG NODE_VERSION="24.22.1"
ARG PNPM_VERSION="10.2.0"
ENV NODE_VERSION=${NODE_VERSION}
ENV PNPM_VERSION=${PNPM_VERSION}

ARG BUNDLE_WITHOUT="development:test"
ENV BUNDLE_WITHOUT=${BUNDLE_WITHOUT}
ENV BUNDLER_VERSION=2.5.16

ARG EXECJS_RUNTIME="Disabled"
ENV EXECJS_RUNTIME=${EXECJS_RUNTIME}

ARG RAILS_SERVE_STATIC_FILES=true
ENV RAILS_SERVE_STATIC_FILES=${RAILS_SERVE_STATIC_FILES}

ARG BUNDLE_FORCE_RUBY_PLATFORM=1
ENV BUNDLE_FORCE_RUBY_PLATFORM=${BUNDLE_FORCE_RUBY_PLATFORM}

ARG RAILS_ENV=production
ENV RAILS_ENV=${RAILS_ENV}
ENV BUNDLE_PATH="/gems"

# apk upgrade picks up Alpine security fixes released after the base image
RUN --mount=type=cache,target=/var/cache/apk,sharing=locked \
  apk update && apk upgrade && apk add \
  build-base \
  openssl \
  tzdata \
  postgresql-client \
  imagemagick \
  git \
  vips \
  && gem install bundler -v "$BUNDLER_VERSION"

# Restrict libvips to its trusted image loaders when generating variants
ENV VIPS_BLOCK_UNTRUSTED=1

COPY --from=node --link /usr/local/bin/node /usr/local/bin/
COPY --from=node-modules --link /usr/local/lib/node_modules /usr/local/lib/node_modules

RUN --mount=type=cache,target=/var/cache/apk,sharing=locked \
  if [ "$RAILS_ENV" != "production" ]; then \
  apk add curl \
  && ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
  && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
  && npm install -g pnpm@${PNPM_VERSION} \
  && pnpm --version; \
  fi

COPY --from=pre-builder --link /gems/ /gems/
COPY --from=pre-builder --link /app /app

# Copy .git_sha file from pre-builder stage
COPY --from=pre-builder --link /app/.git_sha /app/.git_sha

WORKDIR /app

EXPOSE 3000
