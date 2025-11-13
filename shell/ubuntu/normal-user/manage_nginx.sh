#!/bin/bash
SCRIPT_DIR="$(dirname "$0")"
NGINX_BIN="${SCRIPT_DIR}/sbin/nginx"
MANAGE_SCRIPT="$0"

case "$1" in
    start)
        echo "启动Nginx..."
        "$NGINX_BIN"
        ;;
    stop)
        echo "停止Nginx..."
        "$NGINX_BIN" -s stop
        ;;
    reload)
        echo "重载配置..."
        "$NGINX_BIN" -s reload
        ;;
    restart)
        echo "重启Nginx..."
        "$NGINX_BIN" -s stop 2>/dev/null || true
        sleep 2
        "$NGINX_BIN"
        ;;
    status)
        if pgrep -f "$(basename "$NGINX_BIN")" >/dev/null; then
            echo "Nginx正在运行。"
        else
            echo "Nginx未运行。"
        fi
        ;;
    test)
        echo "测试配置文件..."
        "$NGINX_BIN" -t
        ;;
    *)
        echo "用法: $0 {start|stop|reload|restart|status|test}"
        exit 1
        ;;
esac

# 只有在执行了有效命令后才显示这些信息
if [ "$1" != "" ]; then
    echo -e "管理脚本已生成：${MANAGE_SCRIPT}"
    echo -e "常用命令："
    echo -e "  启动：${NGINX_BIN} 或 ${MANAGE_SCRIPT} start"
    echo -e "  停止：${NGINX_BIN} -s stop 或 ${MANAGE_SCRIPT} stop"
    echo -e "  重载配置：${NGINX_BIN} -s reload"
    echo -e "  检查配置：${NGINX_BIN} -t"

    # 重要提示
    echo -e "\n注意："
    echo "1. 非root用户无法绑定1024以下端口（如80）。请修改 conf/nginx.conf 中的端口（例如改为 8080）。"
    echo "2. 启动前执行：source ~/.bashrc 或重新登录，以使PATH生效。"
    echo "3. 若需开机自启，可配置系统服务（需sudo），参考：https://nginx.org/en/docs/control.html"
fi