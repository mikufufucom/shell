#!/bin/bash
# Nginx 管理脚本 (Root权限版本)
MANAGE_SCRIPT="$0"

case "$1" in
    start)
        echo "启动Nginx..."
        nginx
        ;;
    stop)
        echo "停止Nginx..."
        nginx -s stop
        ;;
    reload)
        echo "重载配置..."
        nginx -s reload
        ;;
    restart)
        echo "重启Nginx..."
        nginx -s stop 2>/dev/null || true
        sleep 2
        nginx
        ;;
    status)
        if pgrep -f "nginx" >/dev/null; then
            echo "Nginx正在运行。"
        else
            echo "Nginx未运行。"
        fi
        ;;
    test)
        echo "测试配置文件..."
        nginx -t
        ;;
    *)
        echo "用法: $0 {start|stop|reload|restart|status|test}"
        exit 1
        ;;
esac

# 显示帮助信息
if [ "$1" != "" ]; then
    echo -e "\n管理脚本：${MANAGE_SCRIPT}"
    echo -e "常用命令："
    echo -e "  启动：nginx 或 sudo ${MANAGE_SCRIPT} start"
    echo -e "  停止：nginx -s stop 或 sudo ${MANAGE_SCRIPT} stop"
    echo -e "  重载配置：nginx -s reload"
    echo -e "  检查配置：nginx -t"
    echo -e "  查看状态：sudo ${MANAGE_SCRIPT} status"

    # Root用户专用提示
    echo -e "\n注意："
    echo "1. Root用户可以直接绑定1024以下端口（如80, 443）。"
    echo "2. 系统服务配置参考：https://nginx.org/en/docs/control.html"
fi
