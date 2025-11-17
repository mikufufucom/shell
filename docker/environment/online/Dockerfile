# 使用官方Ubuntu LTS镜像作为基础
FROM ubuntu:22.04

# 设置环境变量，避免交互式安装
# DEBIAN_FRONTEND=noninteractive：防止apt在安装过程中弹出交互界面
# TZ=UTC：设置时区为UTC，确保时间一致性
ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=UTC

# 设置工作目录为/app，后续所有相对路径操作都将基于此目录
WORKDIR /app

# 更新包管理器并安装基础工具
# 替换默认源为阿里云镜像以提升下载速度
# 安装常用系统工具和依赖项，如curl、wget等
# 清理apt缓存以减小镜像体积
RUN sed -i 's|http://archive.ubuntu.com/ubuntu/|http://mirrors.aliyun.com/ubuntu/|g' /etc/apt/sources.list &&\
    apt-get update && apt-get install -y \
    curl \
    wget \
    gnupg \
    lsb-release \
    software-properties-common \
    apt-transport-https \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# 安装JDK (OpenJDK 17)
# 提供Java运行环境支持
RUN apt-get update && apt-get install -y openjdk-17-jdk

# 安装MySQL数据库服务
# 用于数据存储与管理
RUN wget https://repo.mysql.com//mysql-apt-config_0.8.36-1_all.deb && \
    dpkg -i mysql-apt-config_0.8.36-1_all.deb && \
    apt-get update && \
    apt-get install -y mysql-server

# 安装Redis内存数据库
# 用作缓存或消息队列等高性能场景
RUN apt-get update && apt-get install -y redis-server

# 安装Nginx Web服务器
# 用于反向代理、负载均衡及静态资源服务
RUN apt-get update && apt-get install -y nginx

# 配置MySQL运行环境
# 创建mysqld运行所需目录，并设置正确的权限和属主
RUN mkdir -p /var/run/mysqld && \
    chown mysql:mysql /var/run/mysqld && \
    chmod 755 /var/run/mysqld

# 复制初始化脚本到容器中
# init.sh可用于应用部署前的准备工作（例如数据库初始化）
COPY init.sh /tmp/init.sh
RUN chmod +x /tmp/init.sh

# 暴露容器监听的网络端口
# 包括HTTP(80)、MySQL(3306)、Redis(6379)以及应用程序可能使用的端口(8080)
EXPOSE 80 3306 6379 8080

# 创建容器启动脚本
# 启动MySQL、Redis和Nginx服务，并保持容器前台运行
RUN echo '#!/bin/bash\n\
service mysql start\n\
service redis-server start\n\
service nginx start\n\
tail -f /dev/null' > /start.sh && chmod +x /start.sh

# 设置Java相关环境变量
# JAVA_HOME指向OpenJDK 17安装路径
# 将Java可执行文件加入系统PATH中以便全局调用
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH=$JAVA_HOME/bin:$PATH

# 健康检查配置
# 每隔30秒尝试访问本地Web服务一次，超时时间为10秒
# 初始等待期为5秒，连续失败3次后判定容器不健康
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost/ || exit 1

# 设置容器启动时执行的命令
# 执行自定义启动脚本/start.sh来统一管理各项服务的启停
CMD ["/bin/bash", "/start.sh"]
