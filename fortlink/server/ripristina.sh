#!/bin/bash
# Torna all'hbbs ufficiale: bash ripristina.sh /opt/fortlink-server/docker-compose.yml.bak-...
set -euo pipefail
cp "$1" /opt/fortlink-server/docker-compose.yml
cd /opt/fortlink-server && docker compose up -d hbbs && docker ps --filter name=fortlink-hbbs --format '{{.Image}} {{.Status}}'
