FROM openjdk:8-jre-slim

# 用于标识镜像的维护者与描述
LABEL author="xiaoli" description="用于更新mos服务"

# 定义构建参数，默认值为 ROOT
ARG LOG_PATH=/usr/local/logs

# 声明容器运行时暴露的端口
# 通知Docker在运行时将此端口映射到宿主机
EXPOSE 8080

# 设置容器内的工作目录
# 后续的COPY、RUN等指令将在此目录下执行
WORKDIR /opt/app

# 将构建产物复制到容器工作目录中
# 将target目录下的jar包复制到工作目录并重命名为app.jar
COPY ./target/*.jar ./app.jar

# 声明日志目录为数据卷
# 便于将容器内的日志目录映射到宿主机，实现日志持久化存储
VOLUME ${LOG_PATH}

# 配置容器启动后执行的命令
# 为了提高安全性，考虑需求后决定保留使用 /dev/urandom
ENTRYPOINT ["java","-Djava.security.egd=file:/dev/./urandom","-Dfile.encoding=UTF-8", "-Duser.timezone=Asia/Shanghai","-jar","app.jar"]
