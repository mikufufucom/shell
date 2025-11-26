#!/bin/bash
set -e

mv docker-compose-linux-x86_64 /usr/local/bin/docker-compose

chmod +x /usr/local/bin/docker-compose

echo "$(docker-compose --version)"

echo "Docker Compose installed"

