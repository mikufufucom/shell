#!/bin/bash

# 设置脚本在遇到错误时立即退出
set -e

# 启动 MySQL 服务
echo "Starting MySQL..."
service mysql start
while ! mysqladmin ping --silent; do
    sleep 1
done
echo "✓ MySQL started"

# 启动 Redis 服务
echo "Starting Redis..."
service redis-server start
while ! redis-cli ping &>/dev/null; do
    sleep 1
done
echo "✓ Redis started"

# 启动 Nginx 服务
echo "Starting Nginx..."
service nginx start
while ! pgrep nginx > /dev/null; do
    sleep 1
done
echo "✓ Nginx started"

# 保持容器运行
exec tail -f /dev/null
