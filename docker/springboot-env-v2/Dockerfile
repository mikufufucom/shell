# ==============================
# Build Stage for Nginx
# ==============================
FROM ubuntu:22.04 AS nginx-builder

# 避免交互式提示
ENV DEBIAN_FRONTEND=noninteractive

WORKDIR /build

# 复制 Nginx 源码包
COPY ./nginx/nginx-1.29.2.tar.gz /build/nginx-source.tar.gz

# 安装构建依赖
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    sed -i 's|http://security.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        build-essential \
        libpcre3-dev \
        zlib1g-dev \
        make \
        ca-certificates \
        openssl \
        libssl-dev && \
    rm -rf /var/lib/apt/lists/*

# 解压、编译、安装 Nginx 到临时目录
RUN tar xzf nginx-source.tar.gz && \
    cd nginx-1.29.2 && \
    ./configure \
        --prefix=/opt/app/nginx \
        --sbin-path=/opt/app/nginx/sbin/nginx \
        --conf-path=/opt/app/nginx/conf/nginx.conf \
        --error-log-path=/opt/app/nginx/logs/error.log \
        --http-log-path=/opt/app/nginx/logs/access.log \
        --pid-path=/opt/app/nginx/nginx.pid \
        --lock-path=/opt/app/nginx/nginx.lock \
        --with-http_ssl_module && \
    make -j$(nproc) && \
    make install


# ==============================
# Build Stage for Redis
# ==============================
FROM ubuntu:22.04 AS redis-builder

# 避免交互式提示
ENV DEBIAN_FRONTEND=noninteractive

WORKDIR /build

# 复制 Redis 源码包
COPY ./redis/redis-7.4.7.tar.gz /build/redis-source.tar.gz

# 安装构建依赖
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    sed -i 's|http://security.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        build-essential \
        pkg-config \
        make && \
    rm -rf /var/lib/apt/lists/*

# 解压、编译、安装 Redis 到临时目录
RUN tar xzf redis-source.tar.gz && \
    cd redis-7.4.7 && \
    make -j$(nproc) && \
    make PREFIX=/opt/app/redis install


# ==============================
# Final Runtime Stage
# ==============================
FROM ubuntu:22.04

# 避免交互式提示并设置时区
ENV TZ=Asia/Shanghai \
    DEBIAN_FRONTEND=noninteractive

# 设置工作目录
WORKDIR /opt/app

# --- 从 Nginx 构建阶段复制二进制文件 ---
COPY --from=nginx-builder /opt/app/nginx /opt/app/nginx

# --- 从 Redis 构建阶段复制二进制文件 ---
COPY --from=redis-builder /opt/app/redis /opt/app/redis

# --- 安装 MySQL (直接使用 deb 包) ---
# 复制 MySQL deb 包
COPY ./mysql/mysql-server_8.4.7-1ubuntu22.04_amd64.deb-bundle.tar /tmp/mysql-deb-bundle.tar

# -----------------------------
# 安装 MySQL
# -----------------------------
# 解压 deb 包并安装
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    sed -i 's|http://security.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    set -eux; \
    cd /tmp && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        openssl \
        libssl-dev && \
    mkdir mysql-debs && \
    tar xf mysql-deb-bundle.tar -C mysql-debs && \
    dpkg -i mysql-debs/*.deb || true && \
    # 重新更新包列表并修复依赖
    apt-get update && \
    apt-get install -f -y && \
    # 设置 root 密码为空，允许无密码登录（后续 init.sh 中会设置）
    echo "mysql-community-server mysql-community-server/root-pass password ''" | debconf-set-selections && \
    echo "mysql-community-server mysql-community-server/re-root-pass password ''" | debconf-set-selections && \
    # 清理安装包和缓存
    rm -rf /tmp/mysql-deb-bundle.tar /tmp/mysql-debs && \
    rm -rf /var/lib/apt/lists/* && \
    # 创建 MySQL 数据目录
    mkdir -p /opt/app/mysql/data

# --- 安装 JRE (解压即可) ---
# 复制 JRE 压缩包
COPY ./jre/OpenJDK17U-jre_x64_linux_hotspot_17.0.17_10.tar.gz /tmp/openjdk-jre.tar.gz

# 解压 JRE 到 /opt/app/jre
RUN set -eux; \
    cd /tmp && \
    mkdir -p /opt/app/jre && \
    tar xzf openjdk-jre.tar.gz --strip-components=1 -C /opt/app/jre && \
    # 清理安装包
    rm -rf /tmp/openjdk-jre.tar.gz

# --- 复制静态资源和证书 ---
COPY ./certs/ /opt/app/certs/
COPY ./html/ /opt/app/html/

# --- 配置环境变量 ---
ENV JAVA_HOME=/opt/app/jre \
    MYSQL_HOME=/opt/app/mysql \
    REDIS_HOME=/opt/app/redis \
    NGINX_HOME=/opt/app/nginx
ENV PATH=$JAVA_HOME/bin:$MYSQL_HOME/bin:$REDIS_HOME/bin:$NGINX_HOME/sbin:$PATH

# --- 复制应用文件和脚本 ---
COPY ./*.jar /opt/app/app.jar
COPY ./sql/ /opt/app/sql/
COPY init.sh /opt/app/init.sh
COPY start.sh /opt/app/start.sh
RUN set -eux; \
    chmod +x /opt/app/init.sh /opt/app/start.sh && \
    /opt/app/init.sh && \
    rm -rf /opt/app/init.sh

# --- 声明端口 ---
EXPOSE 80 443 3306 6379

# --- 容器启动命令 ---
CMD ["/opt/app/start.sh"]