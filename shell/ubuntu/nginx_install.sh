#!/bin/bash

# 获取Nginx版本和安装目录 read without -r will mangle backslashes.
read -rp "请输入要安装的Nginx版本（例如1.22.1）： " NGINX_VERSION
read -rp "请输入Nginx安装目录（例如/usr/local/nginx）： " NGINX_DIR

# 定义需要的依赖包
DEPENDENCIES=("gcc" "g++" "libpcre3-dev" "zlib1g-dev" "libssl-dev" "make" "wget")

# 更新软件包列表
sudo apt-get update

# 检查依赖并安装缺失的依赖
for package in "${DEPENDENCIES[@]}"
do
    #  检查依赖包 使用双引号避免命令被拆分
    if ! dpkg -l | grep -qw "${package}"; then
        echo "${package} 未安装。正在安装..."
        sudo apt-get install -y "${package}"
        if [ ${?} -ne 0 ]; then
            echo "安装 ${package} 失败。请检查网络连接或手动安装。"
            exit 1
        fi
        echo "${package} 安装成功。"
    else
        echo "${package} 已经安装。"
    fi
done

# 检查并设置 PATH 环境变量
if ! echo "${PATH}" | grep -q "/usr/bin"; then
    if ! grep -q "export PATH=\$PATH:/usr/bin" ~/.bashrc; then
        echo "export PATH=\$PATH:/usr/bin" >> ~/.bashrc
    fi
    export PATH=${PATH}:/usr/bin
fi

if ! echo "${PATH}" | grep -q "/usr/local/bin"; then
    if ! grep -q "export PATH=\$PATH:/usr/local/bin" ~/.bashrc; then
        echo "export PATH=\$PATH:/usr/local/bin" >> ~/.bashrc
    fi
    export PATH=${PATH}:/usr/local/bin
fi

# 检查 make 命令是否可用
if ! command -v make &> /dev/null; then
    echo "make 命令未找到。请确保 make 已被正确安装并添加到 PATH 环境变量中。"
    sudo apt-get install -y make
    if [ $? -ne 0 ]; then
        echo "安装 make 失败。请检查网络连接或手动安装。"
        exit 1
    fi
    echo "make 命令已添加到 PATH 环境变量中。"
fi

# 下载并解压Nginx
if [ -d "${NGINX_DIR}" ]; then
    echo "Nginx目录已经存在。退出安装..."
    exit 1
fi

echo "下载Nginx..."
if [ -f "nginx-${NGINX_VERSION}.tar.gz" ]; then
    echo "Nginx文件已存在。跳过下载步骤..."
else
    echo "下载Nginx..."
    wget http://nginx.org/download/nginx-"${NGINX_VERSION}".tar.gz
    if [ $? -ne 0 ]; then
        echo "下载Nginx失败，请检查版本号和网络连接。"
        exit 1
    fi
fi

tar -zxvf nginx-"${NGINX_VERSION}".tar.gz
cd nginx-"${NGINX_VERSION}" || { echo "Nginx-${NGINX_VERSION} 目录不存在。"; exit 1; }

# 配置、编译和安装Nginx
echo "配置Nginx并添加SSL模块..."
./configure --prefix="${NGINX_DIR}" --with-http_ssl_module
make
sudo make install

# 检查Nginx是否成功安装
if [ $? -eq 0 ]; then
    echo "Nginx成功安装在 ${NGINX_DIR}"
else
    echo "Nginx安装失败"
    exit 1
fi

# 清理临时文件
cd ../
rm -rf nginx-"${NGINX_VERSION}".tar.gz nginx-"${NGINX_VERSION}"

echo "Nginx安装完成。"