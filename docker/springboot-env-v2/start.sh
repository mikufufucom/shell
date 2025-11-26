#!/bin/bash

# === 配置部分 ===
# 工作目录
WORK_DIR="/opt/app"
cd "${WORK_DIR}" || { echo "Error: Failed to change directory to ${WORK_DIR}"; exit 1; }

# 判断是否已初始化
if [ ! -d "/opt/app/mysql/data/mysql" ] && [ -f "/opt/app/bin/init.sh" ]; then
  /opt/app/bin/init.sh --db-name blog
  if [ $? -ne 0 ]; then
      echo "Error: Failed to run init.sh"
      exit 1
  fi
  rm -rf /opt/app/bin/init.sh
else
  echo "MySQL has already been initialized. Skipping init.sh..."
fi

# 日志目录
LOG_BASE_DIR="${WORK_DIR}/logs"
mkdir -p "${LOG_BASE_DIR}/nginx" "${LOG_BASE_DIR}/redis" "${LOG_BASE_DIR}/java"
#创建软链接：将 /opt/app/mysql/logs 映射到挂载目录下的子目录
ln -sf /opt/app/mysql/logs "${LOG_BASE_DIR}/mysql"

# PID 文件路径
MYSQL_PID_FILE="${WORK_DIR}/mysql/run/mysqld.pid"
REDIS_PID_FILE="${WORK_DIR}/redis/redis.pid"
NGINX_PID_FILE="${WORK_DIR}/nginx/nginx.pid"
JAVA_PID_FILE="${WORK_DIR}/java.pid"

# 日志文件路径 (这些仅用于需要重定向的服务，如 Java)
JAVA_LOG_FILE="${LOG_BASE_DIR}/java/java.log"

# 确保 MySQL 运行所需的目录存在
mkdir -p "${WORK_DIR}/mysql/run" "${WORK_DIR}/mysql/data"

# === 核心功能函数 ===

# 函数：停止并等待进程结束
# 参数: $1 = PID 文件路径, $2 = 服务名称
stop_process() {
    local pid_file="$1"
    local name="$2"
    local max_wait=10 # 最大等待秒数

    if [[ -f "$pid_file" ]]; then
        local pid
        pid=$(cat "$pid_file")
        if kill -0 "$pid" 2>/dev/null; then
            echo "Stopping $name (PID: $pid)..."
            kill "$pid"
            # 等待进程优雅退出
            local count=0
            while kill -0 "$pid" 2>/dev/null && [[ $count -lt $max_wait ]]; do
                sleep 1
                ((count++))
            done
            if kill -0 "$pid" 2>/dev/null; then
                echo "Warning: $name did not stop gracefully within ${max_wait}s, force killing..."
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

# 函数：启动一个通用进程
# 参数:
# $1 = 启动命令
# $2 = PID 文件路径
# $3 = 服务名称
# $4 = 日志重定向标志 ("redirect" 或 "native")
# $5 = (可选) 日志文件路径 (仅当 $4 == "redirect" 时使用)
start_generic_process() {
    local command="$1"
    local pid_file="$2"
    local name="$3"
    local log_mode="$4" # "redirect" or "native"
    local log_file="$5" # Used only if log_mode is "redirect"

    # 检查是否已在运行
    if [[ -f "$pid_file" ]]; then
        local pid
        pid=$(cat "$pid_file")
        if kill -0 "$pid" 2>/dev/null; then
           echo "$name is already running (PID: $pid). Skipping start."
           return 0
        else
            echo "Stale PID file found for $name. Removing it."
            rm -f "$pid_file"
        fi
    fi

    echo "Starting $name (log mode: $log_mode)..."

    if [[ "$log_mode" == "redirect" ]]; then
        if [[ -z "$log_file" ]]; then
            echo "Error: Log file path must be provided when log mode is 'redirect' for $name."
            return 1
        fi
        echo "Executing command: $command"
        echo "Redirecting logs to: $log_file"
        # 使用 eval（需确保 command 内容安全）
        eval "nohup $command >> \"$log_file\" 2>&1 &"
    elif [[ "$log_mode" == "native" ]]; then
        echo "Executing command: $command"
        echo "Using service's native logging."
        # 使用 eval（需确保 command 内容安全）
        # 将 nohup 的输出重定向到 /dev/null，让服务自行处理日志
        eval "nohup $command > /dev/null 2>&1 &"
    else
        echo "Error: Invalid log mode '$log_mode' for $name. Use 'redirect' or 'native'."
        return 1
    fi

    local new_pid=$!
    echo $new_pid > "$pid_file"
    # 简单等待一下，让程序有机会写入可能的内部 PID 文件或绑定端口
    # 增加等待时间和重试机制
    local max_wait=10
    local count=0
    while [[ $count -lt $max_wait ]]; do
        if kill -0 "$new_pid" 2>/dev/null; then
            echo "$name started with PID $new_pid."
            return 0
        fi
        sleep 1
        ((count++))
    done

    echo "Failed to start $name."
    if [[ "$log_mode" == "redirect" ]]; then
        echo "Check logs at $log_file."
    else
        echo "Check the service's native log files."
    fi
    rm -f "$pid_file" # 清理失败的 PID 文件
    return 1

}


# === 服务特定函数 ===

# ---- MySQL ----
start_mysql() {
    # 检查是否已在运行
    if [[ -f "$MYSQL_PID_FILE" ]]; then
        local pid
        pid=$(cat "$MYSQL_PID_FILE")
        if kill -0 "$pid" 2>/dev/null; then
           echo "MySQL is already running (PID: $pid). Skipping start."
           return 0
        else
            echo "Stale MySQL PID file found. Removing it."
            rm -f "$MYSQL_PID_FILE"
        fi
    fi

    echo "Starting MySQL (using native logging)..."
    # 启动 MySQL，不重定向输出，让它使用 my.cnf 中的配置
    # 注意：确保 my.cnf 中设置了正确的 log-error 路径
    nohup mysqld \
        --defaults-file=/opt/app/mysql/conf/my.cnf \
        --pid-file="$MYSQL_PID_FILE" \
        --user=mysql \
        > /dev/null 2>&1 & # 不重定向到脚本定义的日志，使用 MySQL 自身日志

    # 等待一小段时间让 PID 文件写入并确认进程存活
    sleep 3
    if [[ -f "$MYSQL_PID_FILE" ]]; then
        local mysql_pid
        mysql_pid=$(cat "$MYSQL_PID_FILE")
        if kill -0 "$mysql_pid" 2>/dev/null; then
            echo "MySQL started with PID $mysql_pid."
        else
            echo "MySQL process seems to have died after startup. Check MySQL's native error log (e.g., $MYSQL_NATIVE_LOG_FILE or in datadir)."
            return 1
        fi
    else
        echo "Failed to find MySQL PID file after startup. Check MySQL's native error log (e.g., $MYSQL_NATIVE_LOG_FILE or in datadir)."
        return 1
    fi
}
stop_mysql() {
    stop_process "$MYSQL_PID_FILE" "MySQL"
}
restart_mysql() {
    stop_mysql
    # 给数据库一些关闭时间
    sleep 2
    start_mysql
}

# ---- Redis ----
start_redis() {
    # 调用通用函数，指定使用原生日志模式
    start_generic_process \
        "${WORK_DIR}/redis/bin/redis-server ${WORK_DIR}/redis/conf/redis.conf" \
        "$REDIS_PID_FILE" \
        "Redis" \
        "native" \
        "" # 空字符串，因为不重定向
}
stop_redis() {
    stop_process "$REDIS_PID_FILE" "Redis"
}
restart_redis() {
    stop_redis
    sleep 1
    start_redis
}

# ---- Java Application ----
start_java() {
    # 调用通用函数，指定重定向日志模式并提供日志文件路径
    start_generic_process \
        "${WORK_DIR}/jre/bin/java -jar ${WORK_DIR}/app.jar" \
        "$JAVA_PID_FILE" \
        "Java Application" \
        "redirect" \
        "$JAVA_LOG_FILE"
}
stop_java() {
    stop_process "$JAVA_PID_FILE" "Java Application"
}
restart_java() {
    stop_java
    sleep 3 # Java 应用通常需要更长的时间来完全停止
    start_java
}

# ---- Nginx ----
start_nginx() {
     # 调用通用函数，指定使用原生日志模式
    start_generic_process \
        "${WORK_DIR}/nginx/sbin/nginx -c ${WORK_DIR}/nginx/conf/nginx.conf" \
        "$NGINX_PID_FILE" \
        "Nginx" \
        "native" \
        "" # 空字符串，因为不重定向
}
stop_nginx() {
    stop_process "$NGINX_PID_FILE" "Nginx"
}
restart_nginx() {
    # 注意：Nginx 通常支持 reload (-s reload)，但 stop/start 更彻底
    stop_nginx
    sleep 1
    start_nginx
}

# === 全局控制函数 ===

all_start() {
    echo "=== Starting all services in order ==="
    # 注意：MySQL 有自己的启动函数，因为它有一些特殊的初始化检查
    start_mysql || { echo "Failed to start MySQL. Aborting."; return 1; }
    start_redis || { echo "Failed to start Redis. Aborting."; return 1; }
    start_java  || { echo "Failed to start Java Application. Aborting."; return 1; }
    start_nginx || { echo "Failed to start Nginx. Aborting."; return 1; }
    echo "=== All services started ==="
    # 保持容器运行
    exec tail -f /dev/null
}

all_stop() {
    echo "=== Stopping all services in order ==="
    stop_nginx
    stop_java
    stop_redis
    stop_mysql
    echo "=== All services stopped ==="
}

all_restart() {
    echo "=== Restarting all services ==="
    all_stop
    sleep 3 # 确保所有服务完全停止
    all_start
    echo "=== All services restarted ==="
}

# === 主执行逻辑 ===

# 处理命令行参数
SERVICE=${1:-all}  # 默认操作对象是 all
ACTION=${2:-start} # 默认动作是 start

# 验证 ACTION 参数
case "$ACTION" in
    start|stop|restart)
        ;;
    *)
        echo "Invalid action '$ACTION'. Usage: $0 [<service>|all] {start|stop|restart}"
        echo "Examples:"
        echo "  $0              # Starts all services"
        echo "  $0 all start    # Starts all services"
        echo "  $0 mysql stop   # Stops MySQL only"
        echo "  $0 redis restart # Restarts Redis only"
        echo "  $0 all restart  # Restarts all services"
        exit 1
        ;;
esac

# 执行对应的操作
case "$SERVICE" in
    mysql)
        "${ACTION}_mysql" # 调用 MySQL 特定的函数
        ;;
    redis|java|nginx)
        "${ACTION}_${SERVICE}" # 调用通用的函数 (start_redis, stop_java 等)
        ;;
    all)
        "all_${ACTION}" # 调用全局控制函数 (all_start, all_stop 等)
        ;;
    *)
        echo "Invalid service '$SERVICE'. Valid services are: mysql, redis, java, nginx, all."
        exit 1
        ;;
esac