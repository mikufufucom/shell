#!/bin/bash

# 查找并设置离线包路径
DOCKER_OFFLINE=$(ls -d docker-*.tgz 2>/dev/null | head -1)
echo "正在检查离线包... ${DOCKER_OFFLINE}"

# 检查Docker是否已安装
if command -v docker >/dev/null 2>&1; then
    echo "Docker 已安装！跳过安装步骤。"
    echo "当前版本：$(docker --version)"
    exit 0
fi

# 检查离线包是否存在
if [ ! -f "${DOCKER_OFFLINE}" ]; then
    echo "错误：未找到 ${DOCKER_OFFLINE} 文件！"
    echo "请确保将下载的离线包放在脚本同一目录下。"
    echo "示例："
    echo "  $ ls -l | grep ${DOCKER_OFFLINE}"
    exit 1
fi

echo "开始安装 Docker（离线版）..."
echo "（提示：需要 sudo 权限，输入密码时请直接按回车）"

# 解压离线包
tar -xzvf "${DOCKER_OFFLINE}"

# 自动定位 Docker 解压目录
DOCKER_DIR=./docker
echo "Docker 解压目录：$DOCKER_DIR"

if [ -z "$DOCKER_DIR" ]; then
    echo "错误：无法找到 Docker 解压目录！"
    echo "请检查 ${DOCKER_OFFLINE} 是否包含 Docker 二进制文件。"
    echo "常见问题：可能下载的不是官方静态包（如官网下载的 docker-28.5.2.tgz）。"
    exit 1
fi

# 复制二进制文件到系统路径
cp "$DOCKER_DIR"/* /usr/local/bin/
echo "已复制 Docker 二进制文件到 /usr/local/bin"

# 验证安装
if command -v docker >/dev/null 2>&1; then
    echo "Docker 安装成功！"
    echo "验证命令：docker --version"
    echo "提示：首次使用需重启终端或执行 'source ~/.bashrc' 使命令生效"
    echo "当前版本：$(docker --version)"
    rm -rf $DOCKER_DIR
else
    echo "安装失败！请检查："
    echo "  1. 是否有权限？（需 sudo）"
    echo "  2. 是否下载了正确的离线包？（官网静态包：https://download.docker.com/linux/static/stable/x86_64/）"
    exit 1
fi

service_file="/etc/systemd/system/docker.service"
if [[ -f "$service_file" ]]; then
    echo "服务文件 '$service_file' 已存在。"
    echo "请手动修改 '$service_file' 文件，将 'ExecStart' 改为 '/usr/local/bin/dockerd'"
    echo "然后执行 'systemctl daemon-reload' 重新加载服务配置"
    echo "最后执行 'systemctl start docker' 启动 Docker"
    exit 1
fi

service_file="/etc/systemd/system/docker.service"
if [[ -f "$service_file" ]]; then
    echo "服务文件 '$service_file' 已存在，跳过创建。"
else
    echo "[✓] 正在创建 Docker systemd 服务配置..."
    cat "$service_file" > /dev/null <<'EOF'
[Unit]
Description=Docker Application Container Engine
Documentation=https://docs.docker.com
After=network-online.target firewalld.service
Wants=network-online.target

[Service]
Type=notify
ExecStart=/usr/local/bin/dockerd
ExecReload=/bin/kill -s HUP $MAINPID
TimeoutSec=0
RestartSec=2
Restart=always
StartLimitBurst=3
StartLimitInterval=60s
LimitNOFILE=infinity
LimitNPROC=infinity
LimitCORE=infinity
Delegate=yes
KillMode=process

[Install]
WantedBy=multi-user.target
EOF
    # 检查是否创建成功
    if [[ $? -ne 0 ]]; then
        echo "错误：创建服务文件 '$service_file' 失败！"
        exit 1
    fi
    echo "[✓] Docker systemd 服务配置已创建。"
fi

if [[ -f "/etc/docker/daemon.json" ]]; then
    echo "配置文件 '/etc/docker/daemon.json' 已存在，跳过创建。"
else
    echo "[✓] 创建 Docker 配置文件 '/etc/docker/daemon.json'..."
    mkdir -p /etc/docker
    cat > /etc/docker/daemon.json <<'EOF'
{
	"registry-mirrors": [
		"https://docker.1panel.live",
		"https://hub.1panel.dev",
		"https://docker.fnnas.com",
		"https://docker.m.daocloud.io",
		"https://dockerproxy.net",
		"https://docker.amingg.com",
		"https://docker.anye.in",
		"https://docker.367231.xyz"
	]
}
EOF
    # 检查是否创建成功
    if [[ $? -ne 0 ]]; then
        echo "错误：创建配置文件 '/etc/docker/daemon.json' 失败！"
        exit 1
    fi
    echo "[✓] Docker 配置文件已创建。"
fi

# 重载 systemd 配置
echo "[✓] 正在重载 systemd 配置..."
systemctl daemon-reload

# 启动 Docker
echo "[✓] 正在启动 Docker 服务..."
systemctl start docker

# 设置开机自启
echo "[✓] 正在设置 Docker 开机自启..."
systemctl enable docker

# 检查状态
echo "[✓] 正在检查 Docker 服务状态..."
systemctl --no-pager status docker || { echo "警告：服务状态检查可能有问题，请手动确认"; }

echo "Docker 离线安装和配置完成！"
