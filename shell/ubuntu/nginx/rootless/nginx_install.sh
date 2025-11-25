#!/bin/bash
set -euo pipefail  # 严格模式：遇错退出，未定义变量报错

echo "Nginx 源码安装脚本（非root用户，但需sudo权限）"
echo "================================================"

# 检查当前用户是否有sudo权限
if ! sudo -n true 2>/dev/null; then
    echo "错误：当前用户缺少sudo权限或需要输入密码。请确保用户在sudo组中。"
    exit 1
fi

# 获取用户输入
read -rp "请输入Nginx版本（例如：1.22.1）: " NGINX_VERSION
read -rp "请输入安装目录（建议使用绝对路径，如 /home/$(whoami)/nginx）: " NGINX_DIR

# 检查安装目录是否可写（父目录需可写）
if ! [ -w "$(dirname "$NGINX_DIR")" ]; then
    echo "错误：安装目录的父目录不可写。请选择用户有写权限的路径。"
    exit 1
fi

# 定义依赖包（基于Debian/Ubuntu，CentOS需调整包名）
DEPENDENCIES=("gcc" "g++" "libpcre3-dev" "zlib1g-dev" "libssl-dev" "make" "wget")
echo -e "\n1. 检查并安装依赖包..."
sudo apt-get update
TO_INSTALL=()
for package in "${DEPENDENCIES[@]}"; do
    if ! dpkg -s "$package" &>/dev/null; then
        TO_INSTALL+=("$package")
    fi
done
if [ ${#TO_INSTALL[@]} -gt 0 ]; then
    sudo apt-get install -y "${TO_INSTALL[@]}" || {
        echo "依赖安装失败！请手动执行：sudo apt-get install -y ${TO_INSTALL[*]}"
        exit 1
    }
    echo "依赖安装完成。"
else
    echo "所有依赖已安装。"
fi

# 创建工作目录
WORK_DIR="/tmp/nginx_build_$$"  # 使用PID避免冲突
mkdir -p "$WORK_DIR"
cd "$WORK_DIR" || exit 1

# 下载和解压Nginx源码
echo -e "\n2. 下载Nginx源码..."
SOURCE_PKG="nginx-${NGINX_VERSION}.tar.gz"
if [ ! -f "$SOURCE_PKG" ]; then
    wget "http://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" -O "$SOURCE_PKG" || {
        echo "下载失败！请检查版本号或网络。"
        exit 1
    }
fi
tar -zxf "$SOURCE_PKG" || { echo "解压失败！"; exit 1; }
cd "nginx-${NGINX_VERSION}" || { echo "源码目录不存在"; exit 1; }

# 配置和编译
echo -e "\n3. 配置和编译Nginx..."
./configure --prefix="$NGINX_DIR" \
    --with-http_ssl_module \
    --with-http_gzip_static_module \
    --user="$(whoami)"   # 设置运行用户，避免root
    # 若依赖库手动安装，需添加如 --with-pcre=/path/to/pcre
make || { echo "编译失败！"; exit 1; }

# 安装到用户目录
echo -e "\n4. 安装Nginx..."
make install || { echo "安装失败！"; exit 1; }

# 清理临时文件
cd ~
rm -rf "$WORK_DIR"

# 创建软链接到PATH（可选）
if ! grep -q "export PATH=\$PATH:${NGINX_DIR}/sbin" ~/.bashrc; then
    echo "export PATH=\$PATH:${NGINX_DIR}/sbin" >> ~/.bashrc
    export PATH="$PATH:${NGINX_DIR}/sbin"
fi

echo -e "\n================================================"
echo "Nginx ${NGINX_VERSION} 安装成功！"
echo "安装目录：${NGINX_DIR}"
echo "配置文件：${NGINX_DIR}/conf/nginx.conf"
echo "================================================"
