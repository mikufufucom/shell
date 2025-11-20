#!/bin/bash

# 确保在正确的目录
cd /opt/app

# 日志目录
LOG_BASE_DIR="/opt/app/logs"
mkdir -p "$LOG_BASE_DIR/mysql"
mkdir -p "$LOG_BASE_DIR/nginx"
mkdir -p "$LOG_BASE_DIR/redis"
mkdir -p "$LOG_BASE_DIR/java"

# 函数：停止并等待进程结束
stop_process() {
    local pid_file=$1
    local name=$2
    if [[ -f "$pid_file" ]]; then
        local pid=$(cat "$pid_file")
        if kill -0 "$pid" 2>/dev/null; then
            echo "Stopping $name (PID: $pid)..."
            kill "$pid"
            # 等待最多 10 秒
            local count=0
            while kill -0 "$pid" 2>/dev/null && [[ $count -lt 10 ]]; do
                sleep 1
                ((count++))
            done
            if kill -0 "$pid" 2>/dev/null; then
                 echo "Warning: $name did not stop gracefully, force killing..."
                 kill -9 "$pid"
            fi
            rm -f "$pid_file"
            echo "$name stopped."
        else
             echo "$name PID file exists but process is not running. Removing stale PID file."
             rm -f "$pid_file"
        fi
    else
        echo "$name is not running (no PID file found)."
    fi
}

# 函数：启动进程
start_process() {
    local command=$1
    local log_file=$2
    local name=$3
    echo "Starting $name..."
    nohup $command >> "$log_file" 2>&1 &
    echo $! > "/opt/app/${name}.pid"
    echo "$name started."
}


# --- 处理参数 ---
ACTION=${1:-start} # 默认为 start

case "$ACTION" in
    start|restart)
        echo "Action: $ACTION"
        ;;
    *)
        echo "Usage: $0 {start|restart}"
        exit 1
        ;;
esac

if [[ "$ACTION" == "restart" ]]; then
    echo "Performing restart..."
    # 停止所有服务
    stop_process "/opt/app/mysql/run/mysqld.pid" "MySQL"
    stop_process "/opt/app/redis.pid" "Redis"
    stop_process "/opt/app/nginx/nginx.pid" "Nginx"
    stop_process "/opt/app/java.pid" "Java Application"
    # 稍微等待一下
    sleep 2
fi

# --- 启动服务 ---
# 注意：MySQL 的启动方式比较特殊，因为它不是简单的 nohup 命令
if [[ "$ACTION" == "restart" ]] || [[ ! -f "/opt/app/mysql/run/mysqld.pid" ]] || ! kill -0 "$(cat /opt/app/mysql/run/mysqld.pid)" 2>/dev/null; then
    echo "Starting MySQL..."
    # 确保 socket 和 pid 目录存在
    mkdir -p /opt/app/mysql/run
    # 启动 MySQL
    nohup mysqld --defaults-file=/etc/mysql/my.cnf --datadir=/opt/app/mysql/data --socket=/opt/app/mysql/run/mysqld.sock --pid-file=/opt/app/mysql/run/mysqld.pid >> "$LOG_BASE_DIR/mysql/mysql.log" 2>&1 &
    # 等待一小段时间让 PID 文件写入
    sleep 2
    echo "MySQL started."
else
    echo "MySQL is already running."
fi

# 启动 Redis
start_process "/opt/app/redis/bin/redis-server /opt/app/redis/conf/redis.conf" "$LOG_BASE_DIR/redis/redis.log" "redis"

# 启动 Nginx
start_process "/opt/app/nginx/sbin/nginx -c /opt/app/nginx/conf/nginx.conf" "$LOG_BASE_DIR/nginx/nginx.log" "nginx"

# 启动 Java 应用
start_process "/opt/app/jre/bin/java -jar /opt/app/app.jar" "$LOG_BASE_DIR/java/java.log" "java"

echo "All services initiated ($ACTION). Check logs in $LOG_BASE_DIR for status."