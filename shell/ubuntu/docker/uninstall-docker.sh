#!/bin/bash

# 默认安装路径
INSTALL_PATH="/usr/local/bin"

# 如果传入了参数，则使用传入的路径
if [ $# -gt 0 ]; then
    INSTALL_PATH="$1"
fi

# 检查路径是否存在
if [ ! -d "$INSTALL_PATH" ]; then
    echo "错误：指定的路径 $INSTALL_PATH 不存在！"
    exit 1
fi

echo "开始卸载 Docker，安装路径: $INSTALL_PATH"

# 删除 Docker 相关的二进制文件
rm -f "$INSTALL_PATH/containerd"*
rm -f "$INSTALL_PATH/containerd-shim-runc-v2"*
rm -f "$INSTALL_PATH/ctr"*
rm -f "$INSTALL_PATH/docker"*
rm -f "$INSTALL_PATH/dockerd"*
rm -f "$INSTALL_PATH/docker-init"*
rm -f "$INSTALL_PATH/docker-proxy"*
rm -f "$INSTALL_PATH/runc"*

echo "Docker 卸载完成！"
echo "卸载路径: $INSTALL_PATH"

