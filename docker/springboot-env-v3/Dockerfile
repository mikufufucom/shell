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
        ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# 解压、编译、安装 Nginx 到临时目录
RUN tar xzf nginx-source.tar.gz && \
    cd nginx-1.29.2 && \
    ./configure \
        --prefix=/opt/app/nginx \
        --sbin-path=/opt/app/nginx/sbin/nginx \
        --conf-path=/opt/app/nginx/conf/nginx.conf \
        --pid-path=/opt/app/nginx/nginx.pid \
        --lock-path=/opt/app/nginx/nginx.lock && \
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
# Build Stage for Java
# ==============================
FROM ubuntu:22.04 AS java-builder

WORKDIR /build

# 复制 JRE 压缩包
COPY ./jre/OpenJDK17U-jre_x64_linux_hotspot_17.0.17_10.tar.gz /build/openjdk-jre.tar.gz

# --- 解压 JRE  ---
RUN set -eux; \
    # 解压 JRE 到 /opt/app/jre
    mkdir -p /opt/app/jre && \
    tar xzf openjdk-jre.tar.gz --strip-components=1 -C /opt/app/jre

# ==============================
# Build Stage for MySQL
# ==============================
FROM ubuntu:22.04 AS mysql-builder

WORKDIR /build

# 复制 MySQL 二进制压缩包
COPY ./mysql/mysql-8.4.7-linux-glibc2.28-x86_64-minimal.tar.xz /build/mysql.tar.xz

# 解压 MySQL 到临时目录
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    sed -i 's|http://security.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    set -eux; \
    apt-get update && \
    # 安装xz 解压工具
    apt install -y xz-utils && \
    # 解压 MySQL 到 /opt/app/mysql
    mkdir -p /opt/app/mysql && \
    tar -Jxf /build/mysql.tar.xz -C /opt/app/mysql --strip-components=1 && \
    rm /build/mysql.tar.xz # 清理构建阶段不必要的文件

# ==============================
# Final Runtime Stage
# ==============================
FROM ubuntu:22.04

# 避免交互式提示并设置时区
# --- 配置环境变量 ---
ENV TZ=Asia/Shanghai \
    DEBIAN_FRONTEND=noninteractive \
    JAVA_HOME=/opt/app/jre \
    MYSQL_HOME=/opt/app/mysql \
    REDIS_HOME=/opt/app/redis \
    NGINX_HOME=/opt/app/nginx
ENV PATH=$JAVA_HOME/bin:$MYSQL_HOME/bin:$REDIS_HOME/bin:$NGINX_HOME/sbin:$PATH

# 设置工作目录
WORKDIR /opt/app

# --- 创建 MySQL 用户 ---
RUN groupadd mysql && \
    useradd -r -g mysql -s /bin/false mysql

# --- 从构建阶段复制二进制文件 ---
COPY --from=nginx-builder /opt/app/nginx /opt/app/nginx
COPY --from=redis-builder /opt/app/redis /opt/app/redis
COPY --from=java-builder /opt/app/jre /opt/app/jre
# --- 从新的 MySQL 构建阶段复制已解压的 MySQL 目录 并且赋予mysql用户权限 ---
COPY --chown=mysql:mysql --from=mysql-builder /opt/app/mysql /opt/app/mysql

# --- 复制应用资源 (较常变化) ---
# 复制静态资源
COPY ./html/ /opt/app/html/
# 复制 SQL 脚本
COPY ./sql/ /opt/app/sql/
# 复制应用 Jar 包
COPY ./*.jar /opt/app/app.jar
# 复制脚本 (最后复制经常修改的)
COPY ./bin/ /opt/app/bin/

# --- 安装运行 MySQL 所需的依赖 (保留这部分!) ---
# 注意: 即使 MySQL 文件来自构建阶段，其运行时仍需要这些基础库
# --- 安装 MySQL 运行时依赖 ---
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    sed -i 's|http://security.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    set -eux; \
    apt-get update && \
    # 安装 MySQL 运行时必需的库 (保留!)
    # <-- 关键：保留这些依赖
    apt install -y libaio1 libnuma1 && \
    # APT 缓存清理
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* && \
    chmod +x /opt/app/bin/init.sh /opt/app/bin/start.sh

# --- 声明端口 ---
EXPOSE 80 3306 6379

# --- 容器启动命令 ---
CMD ["/opt/app/bin/start.sh"]
#CMD ["top","-b"]