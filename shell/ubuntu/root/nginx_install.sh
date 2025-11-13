#!/bin/bash

# 启用严格错误处理模式：遇到错误立即退出，使用未设置变量时报错，管道中任意命令失败则整个管道失败
set -euo pipefail

echo "Nginx 编译安装脚本 (Root权限)"
echo "=================================="

# 获取Nginx版本和安装目录
read -rp "请输入要安装的Nginx版本（例如：1.22.1）: " NGINX_VERSION
read -rp "请输入Nginx安装目录（例如：/usr/local/nginx）: " NGINX_DIR

# 定义工作目录和源码包名称
WORK_DIR="/tmp/nginx_build"
SOURCE_PKG="nginx-${NGINX_VERSION}.tar.gz"

# 1. 安装依赖包
echo -e "\n1. 检查并安装依赖包..."
DEPENDENCIES=("gcc" "g++" "libpcre3-dev" "zlib1g-dev" "libssl-dev" "make" "wget")
TO_INSTALL=()

# 精确检查缺失的依赖
for package in "${DEPENDENCIES[@]}"; do
    if ! dpkg -s "${package}" &> /dev/null; then
        TO_INSTALL+=("${package}")
    fi
done

if [ ${#TO_INSTALL[@]} -ne 0 ]; then
    apt-get update
    apt-get install -y "${TO_INSTALL[@]}"
    echo "所有依赖包安装完成。"
else
    echo "所有依赖包均已安装。"
fi

# 2. 处理安装目录
echo -e "\n2. 检查安装目录..."
if [ -d "${NGINX_DIR}" ]; then
    read -rp "目录 ${NGINX_DIR} 已存在。是否删除后重新安装？(y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        rm -rf "${NGINX_DIR}"
        echo "已删除原有目录。"
    else
        echo "安装已取消。"
        exit 0
    fi
fi

# 3. 下载源码
echo -e "\n3. 下载Nginx源码..."
mkdir -p "${WORK_DIR}"
cd "${WORK_DIR}"

if [ ! -f "${SOURCE_PKG}" ]; then
    wget "http://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" -O "${SOURCE_PKG}"
    echo "源码下载完成。"
else
    echo "源码包已存在，跳过下载。"
fi

# 验证源码包
if [ ! -f "${SOURCE_PKG}" ]; then
    echo "错误：找不到源码包 ${SOURCE_PKG}。"
    exit 1
fi

# 4. 解压并编译安装
echo -e "\n4. 解压、配置和编译Nginx..."

# 清理可能存在的旧解压目录
rm -rf "nginx-${NGINX_VERSION}"
tar -zxf "${SOURCE_PKG}"

cd "nginx-${NGINX_VERSION}"

# 配置步骤，增加错误检查
if ! ./configure --prefix="${NGINX_DIR}" --with-http_ssl_module; then
    echo "错误：Nginx 配置失败！请检查依赖和配置选项。"
    exit 1
fi

# 编译和安装，增加错误检查
if ! make; then
    echo "错误：Nginx 编译失败！"
    exit 1
fi

if ! make install; then
    echo "错误：Nginx 安装失败！"
    exit 1
fi

# 5. 收尾工作
echo -e "\n5. 进行收尾工作..."
# 可选：创建软链接到标准路径
if ln -sf "${NGINX_DIR}/sbin/nginx" /usr/local/bin/nginx 2>/dev/null; then
    echo "已创建软链接到 /usr/local/bin/nginx"
else
    echo "注意：无法创建软链接到 /usr/local/bin/nginx（可能需要root权限）"
    echo "请手动将 ${NGINX_DIR}/sbin 添加到 PATH 环境变量"
fi

# 清理工作目录
cd /
rm -rf "${WORK_DIR}"

echo -e "\n=================================="
echo "Nginx ${NGINX_VERSION} 已成功安装到 ${NGINX_DIR}"
echo "启动命令: ${NGINX_DIR}/sbin/nginx"
echo "或: nginx (如果创建了软链接)"
echo "=================================="