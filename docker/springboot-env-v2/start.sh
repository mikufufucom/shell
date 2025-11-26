#!/bin/bash

# === 配置部分 ===
# 工作目录
WORK_DIR="/opt/app"
cd "${WORK_DIR}" || { echo "Error: Failed to change directory to ${WORK_DIR}"; exit 1; }

# 日志目录
LOG_BASE_DIR="${WORK_DIR}/logs"
mkdir -p "${LOG_BASE_DIR}/mysql" "${LOG_BASE_DIR}/nginx" "${LOG_BASE_DIR}/redis" "${LOG_BASE_DIR}/java"

# PID 文件路径
MYSQL_PID_FILE="${WORK_DIR}/mysql/run/mysqld.pid"
REDIS_PID_FILE="${WORK_DIR}/redis/redis.pid"
NGINX_PID_FILE="${WORK_DIR}/nginx/nginx.pid"
JAVA_PID_FILE="${WORK_DIR}/java.pid"

# 日志文件路径 (这些仅用于 Java 应用)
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

# 函数：启动一个通用进程 (用于需要日志重定向的服务，如 Java)
# 参数: $1 = 启动命令, $2 = 日志文件, $3 = PID 文件路径, $4 = 服务名称
start_generic_process_with_log_redirect() {
    local command="$1"
    local log_file="$2"
    local pid_file="$3"
    local name="$4"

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

    echo "Starting $name with log redirect..."
    echo "Executing command: $command"
    echo "Logging to: $log_file"
    #当 command 变量包含带有空格的参数时，使用双引号会将整个命令字符串当作单一命令执行
    #例如：如果 command="java -jar app.jar --param value"，会被当作文件名而非命令执行
    # 使用 eval（需确保 command 内容安全）
    eval "nohup $command >> $log_file 2>&1 &"
    local new_pid=$!
    echo $new_pid > "$pid_file"
    # 简单等待一下，让程序有机会写入可能的内部 PID 文件或绑定端口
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

    echo "Failed to start $name. Check logs at $log_file."
    rm -f "$pid_file" # 清理失败的 PID 文件
    return 1
}

# 函数：启动一个通用进程 (用于使用自身日志系统的服务，如 Nginx, Redis)
# 参数: $1 = 启动命令, $2 = PID 文件路径, $3 = 服务名称
start_generic_process_native_logging() {
    local command="$1"
    local pid_file="$2"
    local name="$3"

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

    echo "Starting $name (using native logging)..."
    echo "Executing command: $command"
    # 使用 eval（需确保 command 内容安全）
    # 注意：这里没有重定向 >> ... 2>&1
    eval "nohup $command > /dev/null 2>&1 &"
    local new_pid=$!
    echo $new_pid > "$pid_file"
    # 简单等待一下，让程序有机会写入可能的内部 PID 文件或绑定端口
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

    echo "Failed to start $name. Check its native log files."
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
    # 注意：--log-error 可以在命令行指定，但最好在 my.cnf 中配置
    # 这里假设 my.cnf 已经配置好了日志路径
    nohup mysqld \
        --defaults-file=/etc/mysql/my.cnf \
        --datadir="${WORK_DIR}/mysql/data" \
        --socket="${WORK_DIR}/mysql/run/mysqld.sock" \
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
            echo "MySQL process seems to have died after startup. Check MySQL's native error log (usually in datadir or specified in my.cnf)."
            return 1
        fi
    else
        echo "Failed to find MySQL PID file after startup. Check MySQL's native error log (usually in datadir or specified in my.cnf)."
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
    # 假设 redis.conf 中已经正确配置了 logfile 和 dir (dir 会影响 dump.rdb 和 appendonly.aof 的位置)
    # 如果需要动态修改配置，可以在启动前处理 redis.conf 文件
    # 例如，确保 redis.conf 包含类似：
    # logfile /opt/app/logs/redis/redis.log
    # dir /opt/app/redis/data

    start_generic_process_native_logging \
        "${WORK_DIR}/redis/bin/redis-server ${WORK_DIR}/redis/conf/redis.conf" \
        "$REDIS_PID_FILE" \
        "Redis"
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
    start_generic_process_with_log_redirect \
        "${WORK_DIR}/jre/bin/java -jar ${WORK_DIR}/app.jar" \
        "$JAVA_LOG_FILE" \
        "$JAVA_PID_FILE" \
        "Java Application"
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
    # 假设 nginx.conf 中已经正确配置了 access_log 和 error_log
    # 例如，在 http 或 server 块中：
    # access_log /opt/app/logs/nginx/access.log;
    # error_log /opt/app/logs/nginx/error.log;

    start_generic_process_native_logging \
        "${WORK_DIR}/nginx/sbin/nginx -c ${WORK_DIR}/nginx/conf/nginx.conf" \
        "$NGINX_PID_FILE" \
        "Nginx"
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
        "${ACTION}_mysql" # 修正：调用正确的函数名 (start_mysql, stop_mysql, restart_mysql)
        ;;
    redis|java|nginx)
        "${ACTION}_${SERVICE}" # 对于其他服务，组合动作用函数名
        ;;
    all)
        "all_${ACTION}" # 对于 all，组合动作用函数名
        ;;
    *)
        echo "Invalid service '$SERVICE'. Valid services are: mysql, redis, java, nginx, all."
        exit 1
        ;;
esac