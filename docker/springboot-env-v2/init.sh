#!/bin/bash

set -e # 遇到错误立即退出

# ============ 参数解析与默认值设置 ============
MYSQL_ROOT_PASS="mysql123456"
DB_NAME="app_db"
MYSQL_APP_USER="user"
MYSQL_APP_PASS="app123456"
REDIS_PASS="redis123456"
GENERATE_CERT=false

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
    --generate-cert)
      GENERATE_CERT=true
      shift 1
      ;;
    -h|--help)
      echo "Usage: $0 [OPTIONS]"
      echo "Options:"
      echo "  --mysql-root-pass PASSWD   MySQL root password (default: mysql123456)"
      echo "  --db-name DBNAME           MySQL application database name (default: app_db)"
      echo "  --mysql-app-user USERNAME  MySQL application username (default: user)"
      echo "  --mysql-app-pass PASSWD    MySQL application user password (default: app123456)"
      echo "  --redis-pass PASSWD        Redis requirepass password (default: redis123456)"
      echo "  --generate-cert            Generate self-signed SSL certificate for Nginx (default: false)"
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

# --- 1. 启动 MySQL ---
echo "Initializing MySQL..."
mkdir -p /opt/app/mysql/data
mkdir -p /opt/app/mysql/run

# 初始化数据目录（仅第一次）
if [ ! -d "/opt/app/mysql/data/mysql" ]; then
  echo "Initializing MySQL data directory..."
  # 确保目录权限正确（新增！）
  chown -R mysql:mysql /opt/app/mysql/data
  chown -R mysql:mysql /opt/app/mysql/run
  mysqld --initialize-insecure \
    --datadir=/opt/app/mysql/data \
    --basedir=/usr \
    --user=mysql
else
  echo "MySQL data directory already initialized, skipping."
fi

# 启动 MySQL 实例
echo "Starting MySQL server..."
/usr/sbin/mysqld --defaults-file=/etc/mysql/my.cnf \
  --datadir=/opt/app/mysql/data \
  --socket=/opt/app/mysql/run/mysqld.sock \
  --pid-file=/opt/app/mysql/run/mysqld.pid \
  --tmpdir=/tmp \
  --user=mysql \
  --innodb-temp-data-file-path=ibtmp1:12M:autoextend:max:500M \
  &
MYSQL_PID=$!

# 等待启动完成
echo "Waiting for MySQL to start..."
timeout 30 sh -c 'until mysqladmin ping --socket=/opt/app/mysql/run/mysqld.sock --silent; do sleep 1; done' || {
  echo "MySQL failed to start within 30 seconds."
  exit 1
}
echo "MySQL started."

# --- 2. 配置 MySQL ---
echo "Configuring MySQL user and database..."

# 设置 root 密码
mysql --socket=/opt/app/mysql/run/mysqld.sock -u root -e \
  "ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASS}';"

# 创建数据库
mysql --socket=/opt/app/mysql/run/mysqld.sock -u root -p"${MYSQL_ROOT_PASS}" -e \
  "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"

# 创建应用用户并授权
mysql --socket=/opt/app/mysql/run/mysqld.sock -u root -p"${MYSQL_ROOT_PASS}" -e \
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
            mysql --socket=/opt/app/mysql/run/mysqld.sock \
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
  if mysqladmin --socket=/opt/app/mysql/run/mysqld.sock -u root -p"${MYSQL_ROOT_PASS}" shutdown; then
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

  # === 可选：清理 MySQL 运行时生成的临时文件 ===
  echo "Cleaning up temporary MySQL files..."
  find /opt/app/mysql/data -name "ib_logfile*" -delete 2>/dev/null || true
  find /opt/app/mysql/data -name "aria_log.*" -delete 2>/dev/null || true
  rm -rf /opt/app/mysql/data/mysql/innodb_temp/* 2>/dev/null || true
  rm -f /opt/app/mysql/run/mysqld.pid /opt/app/mysql/run/mysqld.sock 2>/dev/null || true

  # 清理系统 tmp
  rm -rf /tmp/ib* /tmp/mysql* 2>/dev/null || true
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
logfile ""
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

    access_log  /opt/app/nginx/logs/access.log  main;
    error_log   /opt/app/nginx/logs/error.log;

    sendfile        on;
    keepalive_timeout  65;

    # HTTPS server block
    server {
        listen       443 ssl;
        server_name  localhost;

        ssl_certificate      /opt/app/certs/server.crt; # 自签名证书路径
        ssl_certificate_key  /opt/app/certs/server.key; # 私钥路径

        ssl_session_cache    shared:SSL:1m;
        ssl_session_timeout  5m;

        ssl_ciphers  HIGH:!aNULL:!MD5;
        ssl_prefer_server_ciphers  on;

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

    # HTTP server block - redirects to HTTPS
    server {
        listen 80;
        server_name localhost;
        return 301 https://\$server_name\$request_uri;
    }
}
EOL

# 在现有 GENERATE_CERT=false 之后添加证书检查逻辑
if [ ! -f "/opt/app/certs/server.crt" ] || [ ! -f "/opt/app/certs/server.key" ]; then
    echo "No existing certificates found in /opt/app/certs, will generate new ones."
    GENERATE_CERT=true
else
    echo "Existing certificates found in /opt/app/certs, skipping generation."
fi

# --- 6. 生成自签名 SSL 证书 (根据参数决定) ---
if [ "$GENERATE_CERT" = true ]; then
    echo "Generating self-signed SSL certificate for Nginx..."
    mkdir -p /opt/app/certs
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /opt/app/certs/server.key \
        -out /opt/app/certs/server.crt \
        -subj "/C=US/ST=State/L=City/O=Organization/CN=localhost"
else
    echo "Skipping self-signed certificate generation (--generate-cert not set)."
fi


# --- 7. 最终清理（适用于 Docker 构建阶段）---
echo "Final cleanup: removing caches and temp files..."

# APT 缓存清理
apt-get clean && rm -rf /var/lib/apt/lists/*

# 删除安装包缓存
rm -rf /tmp/mysql* /tmp/redis* /tmp/nginx* /tmp/openjdk* /tmp/*.deb /tmp/*.tar*

# 删除临时 socket、日志等（双重保险）
rm -f /tmp/mysql.sock* /tmp/aria_* /opt/app/mysql/run/* 2>/dev/null || true
rm -rf /opt/app/sql
# 清理 InnoDB 重做日志
rm -rf /opt/app/mysql/data/#innodb_redo/*
rm -rf /opt/app/mysql/data/#innodb_temp/*

echo "Initialization complete. All services cleaned up."