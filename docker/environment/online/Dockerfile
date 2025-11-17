# 使用官方Ubuntu LTS镜像作为基础
FROM ubuntu:22.04

# 设置环境变量，避免交互式安装及时区设定
ENV DEBIAN_FRONTEND=noninteractive \
    TZ=UTC

# 设置工作目录为/app
WORKDIR /app

# 替换默认源为阿里云镜像，并一次性安装所有必需系统工具
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list && \
    apt-get update && \
    apt-get install -y \
        curl \
        wget \
        gnupg \
        lsb-release \
        software-properties-common \
        apt-transport-https \
        ca-certificates \
        openjdk-17-jdk \
        redis-server \
        nginx && \
    # 添加 MySQL APT Repository 并安装 MySQL Server
    wget -O mysql-apt-config.deb https://repo.mysql.com/mysql-apt-config_0.8.36-1_all.deb && \
    echo "mysql-apt-config mysql-apt-config/select-server select mysql-8.0" | debconf-set-selections && \
    dpkg -i mysql-apt-config.deb && \
    apt-get update && \
    apt-get install -y mysql-server && \
    rm -f mysql-apt-config.deb && \
    # 清理缓存减小镜像体积
    rm -rf /var/lib/apt/lists/*

# 配置MySQL运行环境
RUN mkdir -p /var/run/mysqld && \
    chown mysql:mysql /var/run/mysqld && \
    chmod 755 /var/run/mysqld

# 复制初始化脚本并赋予执行权限
COPY init.sh /tmp/init.sh
RUN chmod +x /tmp/init.sh

# 暴露必要端口（移除敏感端口如3306,6379）
EXPOSE 80 8080

# 创建启动脚本并添加服务状态确认逻辑
RUN echo '#!/bin/bash\n\
set -e\n\
echo "Starting MySQL..."\n\
service mysql start\n\
while ! mysqladmin ping --silent; do sleep 1; done\n\
echo "MySQL started."\n\
\n\
echo "Starting Redis..."\n\
service redis-server start\n\
while ! redis-cli ping &>/dev/null; do sleep 1; done\n\
echo "Redis started."\n\
\n\
echo "Starting Nginx..."\n\
service nginx start\n\
while ! pgrep nginx > /dev/null; do sleep 1; done\n\
echo "Nginx started."\n\
\n\
exec tail -f /dev/null' > /start.sh && chmod +x /start.sh

# 设置Java相关环境变量
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH=$JAVA_HOME/bin:$PATH

# 健康检查配置（适度放宽间隔）
HEALTHCHECK --interval=60s --timeout=10s --start-period=10s --retries=3 \
    CMD curl -f http://localhost/ || exit 1

# 设置容器启动命令
CMD ["/bin/bash", "/start.sh"]

