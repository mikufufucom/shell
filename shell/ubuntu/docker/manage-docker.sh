#!/bin/bash

# 显示当前运行的容器列表
docker container ls

# 强制删除名为app:0.0.1的容器
docker container rm -f app:0.0.1

# 停止名为app:0.0.1的容器
docker container stop app:0.0.1

# 显示所有Docker镜像
docker images

# 强制删除名为app:0.0.1的镜像
docker image rm -f app:0.0.1

# 显示正在运行的容器（与docker container ls功能相同）
docker ps

# 使用docker-compose在后台启动服务
docker compose up -d

# 构建当前目录的Dockerfile，标记为app:0.0.1
docker build -t app:0.0.1 .

# 构建当前目录的Dockerfile，标记为app:0.0.1，并使用DOCKER_BUILDKIT=1
DOCKER_BUILDKIT=1 docker build --progress=plain -t app:0.0.1 .

# 显示app:0.0.1镜像的构建历史
docker history app:0.0.1

# 清理构建缓存
docker builder prune

# 在运行的app容器中执行交互式bash shell
docker exec -it app /bin/bash

# 显示app:0.0.1镜像的详细构建历史，包括完整的创建命令和大小信息
docker history --no-trunc --format "{{.CreatedBy}}  {{.Size}}" app:0.0.1

# 注释掉的命令：显示镜像构建历史并删除相关镜像（危险操作）
#docker history --no-trunc --format "{{.CreatedBy}}  {{.Size}}" app:0.0.1 | grep -v "^#" | awk '{print $1}' | xargs docker image rm

# 从app容器复制/opt/app/bin目录到当前主机目录
docker cp app:/opt/app/bin ./

# 将当前主机目录复制到app容器的/opt/app/bin目录
docker cp -a ./ app:/opt/app/bin/

# 查看名为app的容器的日志输出
docker logs  app

# 实时查看名为app的容器的日志输出（类似tail -f）
docker logs -f app

# 实时查看名为app的容器的日志输出，并将日志重定向到app.log文件中
docker logs -f app > app.log

# 从Docker镜像仓库拉取nginx镜像到本地
docker pull app

docker pull app:0.0.1

# 在后台运行一个app容器（使用默认配置）
docker run -d app:0.0.1

# 在后台运行一个app容器，并将宿主机的80端口映射到容器的80端口
docker run -d -p 80:80 app:0.0.1

# 在后台运行一个app容器，将宿主机的80端口映射到容器的80端口，
# 并将当前目录下的html文件夹挂载到容器的/usr/share/nginx/html目录
docker run -d -p 80:80 -v $(pwd)/html:/opt/app/html app:0.0.1

# 将本地的registry/nginx镜像推送到镜像仓库
docker push registry/app:0.0.1
