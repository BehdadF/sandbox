FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# Base system tools
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl wget git ca-certificates gnupg lsb-release \
    build-essential cmake make pkg-config \
    unzip zip tar gzip bzip2 xz-utils \
    ripgrep fd-find jq tree htop \
    locales \
    && locale-gen en_US.UTF-8

ENV LANG=en_US.UTF-8

# ---------- C / C++ ----------
RUN apt-get install -y --no-install-recommends \
    gcc g++ gdb valgrind clang clang-format \
    libssl-dev zlib1g-dev

# ---------- Node.js 22 ----------
RUN curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
    && apt-get install -y nodejs \
    && npm install -g pnpm yarn

# ---------- Python 3.12 ----------
RUN apt-get install -y --no-install-recommends \
    python3 python3-pip python3-venv python3-dev \
    && ln -s /usr/bin/python3 /usr/bin/python

# ---------- Java (OpenJDK 21) ----------
RUN apt-get install -y --no-install-recommends \
    openjdk-21-jdk-headless

# JAVA_HOME set at runtime — architecture-dependent path
RUN ln -s /usr/lib/jvm/java-21-openjdk-* /usr/lib/jvm/java-21
ENV JAVA_HOME=/usr/lib/jvm/java-21

RUN apt-get install -y --no-install-recommends \
    maven gradle

# ---------- Go ----------
ARG GO_VERSION=1.23.4
RUN curl -fsSL "https://go.dev/dl/go${GO_VERSION}.linux-$(dpkg --print-architecture).tar.gz" \
    | tar -C /usr/local -xz

ENV PATH="/usr/local/go/bin:${PATH}"

# ---------- Rust ----------
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y \
    && . /root/.cargo/env && rustup component add rustfmt clippy

ENV PATH="/root/.cargo/bin:${PATH}"

# ---------- Ruby ----------
RUN apt-get install -y --no-install-recommends \
    ruby-full

# ---------- Lua ----------
RUN apt-get install -y --no-install-recommends \
    lua5.4 luarocks

# ---------- Prolog ----------
RUN apt-get install -y --no-install-recommends \
    swi-prolog

# ---------- Dart ----------
ARG DART_VERSION=3.8.1
RUN ARCH="$(dpkg --print-architecture)" && \
    curl -fsSL "https://storage.googleapis.com/dart-archive/channels/stable/release/${DART_VERSION}/sdk/dartsdk-linux-${ARCH}-release.zip" -o /tmp/dart.zip \
    && unzip -q /tmp/dart.zip -d /opt \
    && rm /tmp/dart.zip

ENV PATH="/opt/dart-sdk/bin:${PATH}"

# ---------- Database CLIs ----------
RUN apt-get install -y --no-install-recommends \
    sqlite3 redis-tools postgresql-client

# ---------- Network tools ----------
RUN apt-get install -y --no-install-recommends \
    netcat-openbsd dnsutils iproute2

# ---------- Claude Code ----------
RUN npm install -g @anthropic-ai/claude-code

# ---------- Cleanup ----------
RUN apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/*

WORKDIR /work
