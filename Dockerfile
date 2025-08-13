# # 第一阶段：构建器
# FROM rust:1.82.0 AS builder

# # 设置工作目录
# WORKDIR /app

# # 复制 Cargo.toml 和 Cargo.lock (如果存在)以锁定依赖版本
# COPY Cargo.toml Cargo.lock ./

# # 如果有额外的资源文件或构建脚本，请在此处添加相应的 COPY 指令
# # COPY build.rs ./
# # COPY resources/ ./resources/

# # 创建空的 src 目录并创建 main.rs 文件，以便 cargo 可以解析包
# RUN mkdir -p src && touch src/main.rs

# # 下载依赖但不编译
# RUN cargo fetch

# # 现在复制实际的源代码
# COPY . .

# # 设置环境变量来防止 SQLX 尝试在线迁移数据库
# ENV SQLX_OFFLINE=true

# # 构建可执行文件
# RUN cargo build --release

# # 第二阶段：最终镜像
# FROM rust:1.82.0-slim

# # 安装必要的运行时依赖（如果有的话）
# RUN apt-get update && apt-get install -y \
#     libpq5 \
#     && rm -rf /var/lib/apt/lists/*

# # 设置工作目录
# WORKDIR /app

# ENV APP_ENVIRONMENT production

# COPY --from=builder /app/configuration /app/configuration
# # 从构建器阶段复制生成的二进制文件
# COPY --from=builder /app/target/release/zero2prod2 .

# # 当 `docker run` 是被执行时，启动二进制文件！
# ENTRYPOINT ["./zero2prod2"]

# # Builder stage
# FROM rust:1.82.0 AS builder
# WORKDIR /app
# COPY . .
# ENV SQLX_OFFLINE true
# RUN cargo build --release

# # Runtime stage
# FROM debian:bullseye-slim AS runtime
# WORKDIR /app
# # Copy the compiled binary from the builder environment
# RUN apt-get update -y \
# && apt-get install -y --no-install-recommends openssl \
# # Clean up
# && apt-get autoremove -y \
# && apt-get clean -y \
# && rm -rf /var/lib/apt/lists/*
# # to our runtime environment
# COPY --from=builder /app/target/release/zero2prod2 zero2prod2
# # We need the configuration file at runtime!
# COPY configuration configuration
# ENV APP_ENVIRONMENT=production
# ENTRYPOINT ["./zero2prod2"]

FROM lukemathwalker/cargo-chef:latest-rust-1.82.0 as chef
WORKDIR /app
FROM chef as planner
COPY . .
# Compute a lock-like file for our project
RUN cargo chef prepare --recipe-path recipe.json
FROM chef as builder
COPY --from=planner /app/recipe.json recipe.json
# Build our project dependencies, not our application!
RUN cargo chef cook --release --recipe-path recipe.json
# Up to this point, if our dependency tree stays the same,
# all layers should be cached.
COPY . .
ENV SQLX_OFFLINE=true
# Build our project
RUN cargo build --release --bin zero2prod2
FROM debian:bookworm-slim AS runtime
WORKDIR /app
RUN apt-get update -y \
&& apt-get install -y --no-install-recommends openssl \
# Clean up
&& apt-get autoremove -y \
&& apt-get clean -y \
&& rm -rf /var/lib/apt/lists/*
COPY --from=builder /app/target/release/zero2prod2 zero2prod2
COPY configuration configuration
ENV APP_ENVIRONMENT=production
ENTRYPOINT ["./zero2prod2"]