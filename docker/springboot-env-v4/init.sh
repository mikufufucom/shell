#!/bin/bash

set -e # 遇到错误立即退出

# ============ 参数解析与默认值设置 ============
MYSQL_ROOT_PASS="mysql123456"
DB_NAME="app_db"
MYSQL_APP_USER="user"
MYSQL_APP_PASS="app123456"
REDIS_PASS="redis123456"

# 解析命令行参数
while [[ $# -gt 0 ]]; do
  case $1 in
    --mysql-root-pass)
      MYSQL_ROOT_PASS="$2"
      shift 2
      ;;
    --db-name)
      DB_NAME="$2"
      shift 2
      ;;
    --mysql-app-user)
      MYSQL_APP_USER="$2"
      shift 2
      ;;
    --mysql-app-pass)
      MYSQL_APP_PASS="$2"
      shift 2
      ;;
    --redis-pass)
      REDIS_PASS="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: $0 [OPTIONS]"
      echo "Options:"
      echo "  --mysql-root-pass PASSWD   MySQL root password (default: mysql123456)"
      echo "  --db-name DBNAME           MySQL application database name (default: app_db)"
      echo "  --mysql-app-user USERNAME  MySQL application username (default: user)"
      echo "  --mysql-app-pass PASSWD    MySQL application user password (default: app123456)"
      echo "  --redis-pass PASSWD        Redis requirepass password (default: redis123456)"
      echo "  -h, --help                 Show this help message"
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      echo "Use --help for usage."
      exit 1
      ;;
  esac
done

echo "Starting initialization script..."

echo "Creating log directories..."
# 日志目录
LOG_BASE_DIR="/opt/app/logs"
mkdir -p "${LOG_BASE_DIR}/mysql" "${LOG_BASE_DIR}/nginx" "${LOG_BASE_DIR}/redis" "${LOG_BASE_DIR}/java"
find "${LOG_BASE_DIR}" -mindepth 1 -maxdepth 1 -type d

# --- 0. 创建 MySQL 配置文件目录和文件 ---
echo "Creating MySQL configuration directory and file..."
mkdir -p /opt/app/mysql/conf
mkdir -p /opt/app/mysql/data
mkdir -p /opt/app/mysql/run

# 定义 MySQL 配置文件路径
MYSQL_CUSTOM_CONF_FILE="/opt/app/mysql/conf/my.cnf"

# 检查配置文件是否已存在，如果不存在则创建
if [ ! -f "$MYSQL_CUSTOM_CONF_FILE" ]; then
    echo "Creating custom MySQL config file at $MYSQL_CUSTOM_CONF_FILE..."
    cat > "$MYSQL_CUSTOM_CONF_FILE" <<EOL
[mysqld]
# 基本路径设置
basedir=/opt/app/mysql
datadir=/opt/app/mysql/data
socket=/opt/app/mysql/run/mysqld.sock
pid-file=/opt/app/mysql/run/mysqld.pid
tmpdir=/tmp

# 用户设置
user=mysql

# InnoDB 设置
innodb_temp_data_file_path=ibtmp1:12M:autoextend:max:500M

# 其他常用设置（可选）
# port            = 3306
# bind-address    = 127.0.0.1
# skip-networking # 如果只想通过 socket 连接可以启用
# character-set-server = utf8mb4
# collation-server = utf8mb4_unicode_ci
log-error=${LOG_BASE_DIR}/mysql/mysql_error.log
slow-query-log=1
slow-query-log-file=${LOG_BASE_DIR}/mysql/slow.log
long_query_time=2

[client]
socket=/opt/app/mysql/run/mysqld.sock

[mysql]
socket=/opt/app/mysql/run/mysqld.sock
EOL
    echo "Custom MySQL config file created."
else
    echo "Custom MySQL config file already exists, skipping creation."
fi


# --- 1. 启动 MySQL ---
echo "Initializing MySQL data directory if needed..."

# 初始化数据目录（仅第一次）
if [ ! -d "/opt/app/mysql/data/mysql" ]; then
  echo "Initializing MySQL data directory..."
  # 确保目录权限正确（新增！）
  chown -R mysql:mysql /opt/app/mysql/data
  chown -R mysql:mysql /opt/app/mysql/run
  chown -R mysql:mysql /opt/app/mysql/conf
  chown -R mysql:mysql "${LOG_BASE_DIR}"/mysql
  # 使用自定义配置文件进行初始化
  mysqld --defaults-file="$MYSQL_CUSTOM_CONF_FILE" --initialize-insecure --user=mysql
else
  echo "MySQL data directory already initialized, skipping."
fi

# 启动 MySQL 实例
echo "Starting MySQL server with custom config..."
# 使用自定义配置文件启动 MySQL
/opt/app/mysql/bin/mysqld --defaults-file="$MYSQL_CUSTOM_CONF_FILE" \
  --user=mysql \
  &
MYSQL_PID=$!

# 等待启动完成
echo "Waiting for MySQL to start..."
timeout 30 sh -c 'until mysqladmin ping --socket=/opt/app/mysql/run/mysqld.sock --silent; do sleep 1; done' || {
  echo "MySQL failed to start within 30 seconds."
  # 尝试打印错误日志帮助诊断
  ERROR_LOG=$(grep -i "error" /opt/app/mysql/data/*.err 2>/dev/null | tail -n 5) || true
  if [ -n "$ERROR_LOG" ]; then
      echo "Last few lines from error log:"
      echo "$ERROR_LOG"
  fi
  exit 1
}
echo "MySQL started."

# --- 2. 配置 MySQL ---
echo "Configuring MySQL user and database..."

# 设置 root 密码
/opt/app/mysql/bin/mysql --socket=/opt/app/mysql/run/mysqld.sock -u root -e \
  "ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASS}';"

# 创建数据库
/opt/app/mysql/bin/mysql --socket=/opt/app/mysql/run/mysqld.sock -u root -p"${MYSQL_ROOT_PASS}" -e \
  "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"

# 创建应用用户并授权
/opt/app/mysql/bin/mysql --socket=/opt/app/mysql/run/mysqld.sock -u root -p"${MYSQL_ROOT_PASS}" -e \
  "CREATE USER IF NOT EXISTS '${MYSQL_APP_USER}'@'localhost' IDENTIFIED BY '${MYSQL_APP_PASS}'; \
   GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${MYSQL_APP_USER}'@'localhost'; \
   FLUSH PRIVILEGES;"

# --- 3. 执行 SQL 脚本 ---
echo "Executing SQL scripts if any..."
SQL_DIR="/opt/app/sql"
if [ -d "$SQL_DIR" ]; then
    for sql_file in "$SQL_DIR"/*.sql; do
        if [ -f "$sql_file" ]; then
            echo "Running $sql_file"
            /opt/app/mysql/bin/mysql --socket=/opt/app/mysql/run/mysqld.sock \
                  -u root -p"${MYSQL_ROOT_PASS}" \
                  "${DB_NAME}" < "$sql_file"
        fi
    done
else
    echo "SQL directory $SQL_DIR not found, skipping."
fi


# === 新增：清理和安全关闭 MySQL 函数 ===
cleanup_and_shutdown_mysql() {
  echo "Shutting down MySQL gracefully..."

  # 使用 mysqladmin 关闭（推荐方式）
  if /opt/app/mysql/bin/mysqladmin --socket=/opt/app/mysql/run/mysqld.sock -u root -p"${MYSQL_ROOT_PASS}" shutdown; then
    echo "MySQL shutdown command sent successfully."
  else
    echo "Failed to send shutdown command, killing process $MYSQL_PID..."
    kill -9 "$MYSQL_PID" || true
  fi

  # 等待进程结束
  for i in {1..30}; do
    if ! ps -p "$MYSQL_PID" > /dev/null 2>&1; then
      echo "MySQL process stopped."
      break
    fi
    sleep 1
  done

  if ps -p "$MYSQL_PID" > /dev/null 2>&1; then
    echo "Warning: MySQL process $MYSQL_PID did not stop after 30 seconds."
    kill -9 "$MYSQL_PID" || true
  fi

  # --- 清理 MySQL 数据和临时文件 ---
  echo "Cleaning up MySQL data and temporary files..."
  # 删除 InnoDB 日志文件
  find /opt/app/mysql/data -name "ib_logfile*" -delete 2>/dev/null || true
  # 删除 Aria 引擎日志
  find /opt/app/mysql/data -name "aria_log.*" -delete 2>/dev/null || true
  # 清理 InnoDB 临时表空间内容
  rm -rf /opt/app/mysql/data/mysql/innodb_temp/* 2>/dev/null || true
  # 删除 PID 和 Socket 文件
  rm -f /opt/app/mysql/run/mysqld.pid /opt/app/mysql/run/mysqld.sock 2>/dev/null || true
  # 清理系统 tmp 目录下的 MySQL 相关临时文件
  rm -rf /tmp/ib* /tmp/mysql* 2>/dev/null || true
  # 清理 InnoDB 重做日志和临时文件目录内容 (保留目录结构)
  rm -rf /opt/app/mysql/data/#innodb_redo/* 2>/dev/null || true
  rm -rf /opt/app/mysql/data/#innodb_temp/* 2>/dev/null || true


  # --- 通用最终清理 (适用于 Docker 构建阶段) ---
  echo "Final general cleanup: removing caches and temp files..."

  # 删除临时 socket、日志等（双重保险）
  rm -f /tmp/mysql.sock* /tmp/aria_* 2>/dev/null || true
  # 注意：这里不再删除整个 /opt/app/mysql/run 目录，只清理其内的文件
  # 因为其他服务可能也需要这个 run 目录
  rm -f /opt/app/mysql/run/* 2>/dev/null || true
  rm -rf /opt/app/sql 2>/dev/null || true # 删除 SQL 脚本目录

  echo "All services shut down and cleaned up."
}

# 调用关闭函数
cleanup_and_shutdown_mysql


# --- 4. 配置 Redis ---
echo "Setting up Redis..."
mkdir -p /opt/app/redis/conf
mkdir -p /opt/app/redis/data
REDIS_CONF_FILE="/opt/app/redis/conf/redis.conf"

# 写入 Redis 配置（密码变量注入）
cat > "$REDIS_CONF_FILE" <<EOL
daemonize no
port 6379
bind 127.0.0.1
timeout 0
tcp-keepalive 0
loglevel notice
logfile /opt/app/logs/redis/redis.log
databases 16
save 900 1
save 300 10
save 60 10000
stop-writes-on-bgsave-error yes
rdbcompression yes
rdbchecksum yes
dbfilename dump.rdb
dir /opt/app/redis/data
slave-serve-stale-data yes
slave-read-only yes
repl-diskless-sync no
repl-diskless-sync-delay 5
repl-disable-tcp-nodelay no
slave-priority 100
appendonly no
appendfilename "appendonly.aof"
appendfsync everysec
no-appendfsync-on-rewrite no
auto-aof-rewrite-percentage 100
auto-aof-rewrite-min-size 64mb
aof-load-truncated yes
lua-time-limit 5000
slowlog-log-slower-than 10000
slowlog-max-len 128
latency-monitor-threshold 0
notify-keyspace-events ""
hash-max-ziplist-entries 512
hash-max-ziplist-value 64
list-max-ziplist-size -2
list-compress-depth 0
set-max-intset-entries 512
zset-max-ziplist-entries 128
zset-max-ziplist-value 64
hll-sparse-max-bytes 3000
activerehashing yes
client-output-buffer-limit normal 0 0 0
client-output-buffer-limit slave 256mb 64mb 60
client-output-buffer-limit pubsub 32mb 8mb 60
hz 10
aof-rewrite-incremental-fsync yes
# 设置密码
requirepass ${REDIS_PASS}
EOL

# --- 5. 配置 Nginx ---
echo "Setting up Nginx..."
mkdir -p /opt/app/nginx/conf
mkdir -p /opt/app/nginx/logs
mkdir -p /opt/app/html # 确保 HTML 目录存在

NGINX_CONF_FILE="/opt/app/nginx/conf/nginx.conf"

# 创建 Nginx 配置文件
cat > "$NGINX_CONF_FILE" <<EOL
worker_processes  1;
events {
    worker_connections  1024;
}
http {
    include       mime.types;
    default_type  application/octet-stream;

    log_format  main  '\$remote_addr - \$remote_user [\$time_local] "\$request" '
                      '\$status \$body_bytes_sent "\$http_referer" '
                      '"\$http_user_agent" "\$http_x_forwarded_for"';

    access_log  /opt/app/logs/nginx/access.log  main;
    error_log   /opt/app/logs/nginx/error.log;

    sendfile        on;
    keepalive_timeout  65;

    server {
        listen 80;
        server_name localhost;

        location / {
            root   /opt/app/html;
            index  index.html index.htm;
        }

        # Proxy pass for Spring Boot backend API (e.g., /api/*)
        location /api/ {
            proxy_pass http://127.0.0.1:8080/; # Java 应用监听 8080
            proxy_set_header Host \$host;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto \$scheme;
        }
    }
}
EOL

echo "Initialization complete. Waiting for manual service start or container run..."
