#!/bin/bash

# 配置：统一管理镜像标签和容器名（根据项目修改）
IMAGE_TAG="app:0.0.1"
CONTAINER_NAME="app"

# 显示交互菜单
show_menu() {
    echo -e "\n\033[1;36m===== Docker 管理工具 =====\033[0m"
    echo "1. 列出正在运行的容器"
    echo "2. 停止并删除容器（安全操作）"
    echo "3. 列出所有镜像"
    echo "4. 删除镜像（$IMAGE_TAG）"
    echo "5. 启动服务（docker-compose）"
    echo "6. 构建镜像（$IMAGE_TAG）"
    echo "7. 查看镜像构建历史"
    echo "8. 清理构建缓存"
    echo "9. 进入容器交互式 shell"
    echo "10. 从容器复制文件到当前目录"
    echo "11. 从当前目录复制文件到容器"
    echo "12. 查看容器日志"
    echo "13. 退出工具"
    echo -n "选择操作（1-13）: "
}

# 主循环：用户交互
while true; do
    show_menu
    read -r choice

    case $choice in
        1)
            echo -e "\n\033[1;32m[✓] 正在列出运行中的容器...\033[0m"
            docker container ls
            ;;
        2)
            echo -e "\n\033[1;33m[⚠] 停止并删除容器 '$CONTAINER_NAME'（需确认）\033[0m"
            if docker container inspect "$CONTAINER_NAME" &>/dev/null; then
                docker container stop "$CONTAINER_NAME" && docker container rm -f "$CONTAINER_NAME"
                echo -e "\033[1;32m[✓] 容器已安全删除\033[0m"
            else
                echo -e "\033[1;31m[✗] 容器 '$CONTAINER_NAME' 不存在\033[0m"
            fi
            ;;
        3)
            echo -e "\n\033[1;32m[✓] 正在列出所有镜像...\033[0m"
            docker images
            ;;
        4)
            echo -e "\n\033[1;33m[⚠] 删除镜像 '$IMAGE_TAG'（需确认）\033[0m"
            if docker image inspect "$IMAGE_TAG" &>/dev/null; then
                docker image rm -f "$IMAGE_TAG"
                echo -e "\033[1;32m[✓] 镜像已删除\033[0m"
            else
                echo -e "\033[1;31m[✗] 镜像 '$IMAGE_TAG' 不存在\033[0m"
            fi
            ;;
        5)
            echo -e "\n\033[1;32m[✓] 启动服务（docker-compose up -d）...\033[0m"
            docker compose up -d
            ;;
        6)
            echo -e "\n\033[1;32m[✓] 构建镜像 '$IMAGE_TAG'...\033[0m"
            docker build -t "$IMAGE_TAG" .
            ;;
        7)
            echo -e "\n\033[1;32m[✓] 查看镜像构建历史...\033[0m"
            docker history "$IMAGE_TAG"
            ;;
        8)
            echo -e "\n\033[1;32m[✓] 清理构建缓存...\033[0m"
            docker builder prune -f
            ;;
        9)
            echo -e "\n\033[1;32m[✓] 进入容器 shell（$CONTAINER_NAME）...\033[0m"
            docker exec -it "$CONTAINER_NAME" /bin/bash
            ;;
        10)
            echo -e "\n\033[1;32m[✓] 从容器复制文件到当前目录...\033[0m"
            docker cp "$CONTAINER_NAME:/opt/app/bin" .
            echo -e "文件已复制到当前目录（路径: ./bin）"
            ;;
        11)
            echo -e "\n\033[1;32m[✓] 从当前目录复制文件到容器...\033[0m"
            docker cp -a ./ "$CONTAINER_NAME:/opt/app/bin"
            echo -e "文件已复制到容器（路径: /opt/app/bin）"
            ;;
        12)
            echo -e "\n\033[1;32m[✓] 查看容器日志（$CONTAINER_NAME）...\033[0m"
            docker logs "$CONTAINER_NAME"
            ;;
        13)
            echo -e "\n\033[1;34m[✓] 工具已退出，祝你开发愉快！\033[0m"
            exit 0
            ;;
        *)
            echo -e "\033[1;31m[✗] 无效选项，请输入 1-13\033[0m"
            ;;
    esac
done