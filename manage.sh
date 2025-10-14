#!/usr/bin/env bash
set -e
IMAGE_NAME="vscode-vnc-nix:latest"
CONTAINER_NAME="vscode-vnc"
case "$1" in
  build)
    echo "--> Building Docker image..."
    nix build ".#" --out-link ./docker-image.tar.gz
    docker load < ./docker-image.tar.gz
    ;;
  run)
    docker stop $CONTAINER_NAME 2>/dev/null || true
    docker rm $CONTAINER_NAME 2>/dev/null || true
    docker run -d --name $CONTAINER_NAME -p 6080:6080 --shm-size=2gb $IMAGE_NAME
    echo "--> Container is running. Access it at http://localhost:6080 (or your cloud IDE's public URL for port 6080)."
    ;;
  stop)
    docker stop $CONTAINER_NAME && docker rm $CONTAINER_NAME
    ;;
  logs)
    docker logs -f $CONTAINER_NAME
    ;;
  *)
    echo "Usage: $0 {build|run|stop|logs}"
    exit 1
    ;;
esac
