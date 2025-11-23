# 使用 Ubuntu 22.04 作为基础镜像
FROM ubuntu:22.04

# 避免在安装过程中交互式提示， 同时设置时区
ENV TZ=Asia/Shanghai \
    DEBIAN_FRONTEND=noninteractive

# 设置工作目录
WORKDIR /opt/app

# 复制离线安装包到容器内
COPY ./mysql/mysql-server_8.4.7-1ubuntu22.04_amd64.deb-bundle.tar /tmp/mysql-deb-bundle.tar
COPY ./redis/redis-7.4.7.tar.gz /tmp/redis-source.tar.gz
COPY ./nginx/nginx-1.29.2.tar.gz /tmp/nginx-source.tar.gz
COPY ./jre/OpenJDK17U-jre_x64_linux_hotspot_17.0.17_10.tar.gz /tmp/openjdk-jre.tar.gz

# 复制证书和静态 HTML 文件
COPY ./certs/ /opt/app/certs/
COPY ./html/ /opt/app/html/

# 安装编译依赖项 (用于从源码编译 Nginx) 和 tzdata 以支持时区
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    sed -i 's|http://security.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    set -eux; \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        build-essential \
        libpcre3-dev \
        zlib1g-dev \
        make \
        wget \
        pkg-config \
        ca-certificates \
        openssl \
        libssl-dev \
        tzdata && \
    ln -sf /usr/share/zoneinfo/$TZ /etc/localtime && \
    echo $TZ > /etc/timezone && \
    rm -rf /var/lib/apt/lists/*

# -----------------------------
# 安装 MySQL
# -----------------------------
# 解压 deb 包并安装
RUN set -eux; \
    cd /tmp && \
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

# -----------------------------
# 安装 Redis
# -----------------------------
# 解压、编译、安装 Redis 到 /opt/app/redis
RUN set -eux; \
    cd /tmp && \
    tar xzf redis-source.tar.gz && \
    cd redis-7.4.7 && \
    # make -j$(nproc) 来利用多核加速编译
    make -j$(nproc) && \
    make PREFIX=/opt/app/redis install && \
    # 清理源码和安装包
    rm -rf /tmp/redis-source.tar.gz /tmp/redis-7.4.7 && \
    # 创建 Redis 配置和数据目录
    mkdir -p /opt/app/redis/conf && \
    mkdir -p /opt/app/redis/data

# -----------------------------
# 安装 Nginx
# -----------------------------
# 解压、编译、安装 Nginx 到 /opt/app/nginx
RUN set -eux; \
    cd /tmp && \
    tar xzf nginx-source.tar.gz && \
    cd nginx-1.29.2 && \
    # 配置 Nginx 编译选项，指定安装路径为 /opt/app/nginx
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
    make install && \
    # 清理源码和安装包
    rm -rf /tmp/nginx-source.tar.gz /tmp/nginx-1.29.2 && \
    # 创建 Nginx 日志目录
    mkdir -p /opt/app/nginx/logs

# -----------------------------
# 安装 JRE
# -----------------------------
# 解压 JRE 到 /opt/app/jre
RUN set -eux; \
    cd /tmp && \
    mkdir -p /opt/app/jre && \
    tar xzf openjdk-jre.tar.gz --strip-components=1 -C /opt/app/jre && \
    # 清理安装包
    rm -rf /tmp/openjdk-jre.tar.gz

# -----------------------------
# 配置环境变量
# -----------------------------
ENV JAVA_HOME=/opt/app/jre \
    MYSQL_HOME=/opt/app/mysql \
    REDIS_HOME=/opt/app/redis \
    NGINX_HOME=/opt/app/nginx
ENV PATH=$JAVA_HOME/bin:$MYSQL_HOME/bin:$REDIS_HOME/bin:$NGINX_HOME/sbin:$PATH

# -----------------------------
# 复制应用程序文件和脚本
# -----------------------------
# 复制 Spring Boot Jar 包
COPY ./*.jar /opt/app/app.jar

# 复制 SQL 脚本 (可选)
COPY ./sql/ /opt/app/sql/

# 复制并使脚本可执行
COPY init.sh /opt/app/init.sh
COPY start.sh /opt/app/start.sh
RUN set -eux; \
    chmod +x /opt/app/init.sh /opt/app/start.sh && \
    /opt/app/init.sh && \
    rm -rf /opt/app/init.sh

# -----------------------------
# 声明端口
# -----------------------------
EXPOSE 80 443 3306 6379

# -----------------------------
# 容器启动命令
# -----------------------------
# 运行启动脚本
CMD ["/opt/app/start.sh"]