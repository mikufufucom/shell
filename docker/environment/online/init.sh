#!/bin/bash

# 接收参数作为密码
REDIS_PASSWORD=${1:-password}
MYSQL_PASSWORD=${2:-password}

# MySQL初始化
# 检查MySQL数据目录是否存在，如果不存在则进行初始化操作
# 包括：初始化数据库、启动服务、设置root用户密码等
if [ ! -d "/var/lib/mysql/mysql" ]; then
    echo "Initializing MySQL database..."
    mysqld --initialize-insecure --user=mysql
    service mysql start
    mysql -e "ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${MYSQL_PASSWORD}';"
    mysql -e "FLUSH PRIVILEGES;"
    echo "MySQL initialized with root password: ${MYSQL_PASSWORD}"
fi

# Redis配置调整
# 修改Redis配置文件，允许外部连接并关闭保护模式
sed -i 's/bind 127.0.0.1 ::1/bind 0.0.0.0/g' /etc/redis/redis.conf
sed -i 's/protected-mode yes/protected-mode no/g' /etc/redis/redis.conf
sed -i "s/# requirepass foobared/requirepass ${REDIS_PASSWORD}/g" /etc/redis/redis.conf

# Nginx基础配置
# 配置Nginx默认站点，返回欢迎信息
echo "server {
    listen 80;
    server_name localhost;
    location / {
        return 200 'Welcome to Dev Environment';
        add_header Content-Type text/plain;
    }
}" > /etc/nginx/sites-available/default

echo "Development environment initialization completed!"
