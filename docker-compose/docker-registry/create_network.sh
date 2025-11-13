#!/bin/bash

NETWORK_NAME="registry-network"

# Prompt user for subnet and gateway
read -rp "请输入子网IP段 (例如: 192.168.10.0/24): " SUBNET
read -rp "请输入网关 (例如: 192.168.10.1): " GATEWAY

# Check if the network exists
if ! docker network ls | grep -q $NETWORK_NAME; then
  echo "网络 $NETWORK_NAME 不存在。正在创建..."
  docker network create --subnet="${SUBNET}" --gateway="${GATEWAY}" $NETWORK_NAME
  echo "网络 $NETWORK_NAME 创建成功。"
else
  echo "网络 $NETWORK_NAME 已经存在。"
fi