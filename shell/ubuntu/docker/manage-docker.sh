#!/bin/bash

# 使用说明：./manage-docker.sh --image <镜像名> --container <容器名>
# 例如：./manage-docker.sh --image myapp:1.0 --container myapp-container

# 默认配置（可通过命令行参数覆盖）
DEFAULT_IMAGE="app:0.0.1"
DEFAULT_CONTAINER="app"

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case "$1" in
        --image)
            IMAGE_TAG="$2"
            shift 2
            ;;
        --container)
            CONTAINER_NAME="$2"
            shift 2
            ;;
        *)
            echo "错误：未知参数 '$1'"
            echo "使用方法：$0 --image <镜像名> --container <容器名>"
            exit 1
            ;;
    esac
done

# 如果未提供参数，使用默认值
IMAGE_TAG="${IMAGE_TAG:-$DEFAULT_IMAGE}"
CONTAINER_NAME="${CONTAINER_NAME:-$DEFAULT_CONTAINER}"

# 颜色定义
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[1;34m'
NC='\033[0m' # 无颜色

# 显示交互菜单
show_menu() {
    echo -e "\n${BLUE}===== Docker 管理工具 (${IMAGE_TAG} / ${CONTAINER_NAME}) =====${NC}"
    echo "1. 列出运行中的容器"
    echo "2. 停止并删除容器"
    echo "3. 列出所有镜像"
    echo "4. 删除镜像（$IMAGE_TAG）"
    echo "5. 启动服务（docker-compose）"
    echo "6. 构建镜像（$IMAGE_TAG）"
    echo "7. 查看镜像构建历史"
    echo "8. 清理构建缓存"
    echo "9. 进入容器交互式 shell"
    echo "10. 从容器复制文件到主机（自定义路径）"
    echo "11. 从主机复制文件到容器（自定义路径）"
    echo "12. 查看容器日志（非实时）"
    echo "13. 实时查看容器日志"
    echo "14. 保存容器日志到文件"
    echo "15. 退出工具"
    echo -n "选择操作（1-15）: "
}

# 检查容器是否存在
container_exists() {
    docker inspect "$CONTAINER_NAME" &>/dev/null
}

# 检查镜像是否存在
image_exists() {
    docker inspect "$IMAGE_TAG" &>/dev/null
}

# 主循环：用户交互
while true; do
    show_menu
    read -r choice

    case $choice in
        1)
            echo -e "\n${GREEN}[✓] 正在列出运行中的容器...${NC}"
            docker container ls
            ;;
        2)
            echo -e "\n${YELLOW}[⚠] 停止并删除容器 ${CONTAINER_NAME}（需确认）${NC}"
            if container_exists; then
                docker container stop "$CONTAINER_NAME" && docker container rm -f "$CONTAINER_NAME"
                echo -e "${GREEN}[✓] 容器已安全删除${NC}"
            else
                echo -e "${RED}[✗] 容器 ${CONTAINER_NAME} 不存在${NC}"
            fi
            ;;
        3)
            echo -e "\n${GREEN}[✓] 正在列出所有镜像...${NC}"
            docker images
            ;;
        4)
            echo -e "\n${YELLOW}[⚠] 删除镜像 ${IMAGE_TAG}（需确认）${NC}"
            if image_exists; then
                docker image rm -f "$IMAGE_TAG"
                echo -e "${GREEN}[✓] 镜像已删除${NC}"
            else
                echo -e "${RED}[✗] 镜像 ${IMAGE_TAG} 不存在${NC}"
            fi
            ;;
        5)
            echo -e "\n${GREEN}[✓] 启动服务（docker-compose up -d）...${NC}"
            docker compose up -d
            ;;
        6)
            echo -e "\n${GREEN}[✓] 构建镜像 ${IMAGE_TAG}...${NC}"
            docker build -t "$IMAGE_TAG" .
            ;;
        7)
            echo -e "\n${GREEN}[✓] 查看镜像构建历史...${NC}"
            docker history "$IMAGE_TAG"
            ;;
        8)
            echo -e "\n${GREEN}[✓] 清理构建缓存...${NC}"
            docker builder prune -f
            ;;
        9)
            echo -e "\n${GREEN}[✓] 进入容器 shell (${CONTAINER_NAME})...${NC}"
            if container_exists; then
                docker exec -it "$CONTAINER_NAME" /bin/bash
            else
                echo -e "${RED}[✗] 容器 ${CONTAINER_NAME} 不存在${NC}"
            fi
            ;;
        10)
            echo -e "\n${BLUE}[+] 从容器复制文件到主机（自定义路径）${NC}"
            read -p "输入容器路径（例如: /opt/app/bin）: " container_path
            read -p "输入本地目标路径（例如: ./app-bin）: " local_path

            if [ -z "$container_path" ] || [ -z "$local_path" ]; then
                echo -e "${RED}[✗] 路径不能为空${NC}"
            elif docker cp "$CONTAINER_NAME:$container_path" "$local_path" &>/dev/null; then
                echo -e "${GREEN}[✓] 文件已复制到: $local_path${NC}"
            else
                echo -e "${RED}[✗] 复制失败（检查路径是否存在）${NC}"
            fi
            ;;
        11)
            echo -e "\n${BLUE}[+] 从主机复制文件到容器（自定义路径）${NC}"
            read -p "输入本地源路径（例如: ./app-bin）: " local_path
            read -p "输入容器目标路径（例如: /opt/app/bin）: " container_path

            if [ -z "$local_path" ] || [ -z "$container_path" ]; then
                echo -e "${RED}[✗] 路径不能为空${NC}"
            elif docker cp "$local_path" "$CONTAINER_NAME:$container_path" &>/dev/null; then
                echo -e "${GREEN}[✓] 文件已复制到容器: $container_path${NC}"
            else
                echo -e "${RED}[✗] 复制失败（检查本地文件是否存在）${NC}"
            fi
            ;;
        12)
            echo -e "\n${GREEN}[✓] 查看容器日志...${NC}"
            docker logs "$CONTAINER_NAME"
            ;;
        13)
            echo -e "\n${GREEN}[✓] 实时查看容器日志...${NC}"
            docker logs -f "$CONTAINER_NAME"
            ;;
        14)
            echo -e "\n${BLUE}[+] 保存容器日志到文件...${NC}"
            read -p "输入日志文件名（例如: app.log）: " log_file

            if [ -z "$log_file" ]; then
                echo -e "${RED}[✗] 文件名不能为空${NC}"
            else
                docker logs -f "$CONTAINER_NAME" > "$log_file" 2>&1 &
                echo -e "${GREEN}[✓] 日志正在保存到: $log_file${NC}"
                echo "（按 Ctrl+C 停止日志捕获）"
            fi
            ;;
        15)
            echo -e "\n${BLUE}[✓] 工具已退出，祝你开发愉快！${NC}"
            exit 0
            ;;
        *)
            echo -e "${RED}[✗] 无效选项，请输入 1-15${NC}"
            ;;
    esac
done