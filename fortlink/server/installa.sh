#!/bin/bash
# Installa l'hbbs FortLink (registrazione TCP/WebSocket) al posto di quello ufficiale.
set -euo pipefail
TAG=fortlink-hbbs:1.1.16-fl3
SRV=/opt/fortlink-server
DIR=$SRV/hbbs-fortlink
SNIP=/etc/nginx/snippets/fortlink-ws.conf
cd "$DIR"
echo "== 1. Verifica integrita'"; sha256sum -c SHA256SUMS
echo "== 2. Immagine $TAG"; docker build -q -t "$TAG" "$DIR"
echo "== 3. docker-compose.yml (backup + immagine hbbs)"
cd "$SRV"; BK=docker-compose.yml.bak-$(date +%F-%H%M%S); cp docker-compose.yml "$BK"; echo "backup: $SRV/$BK"
sed -i '0,/^    image: .*/s//    image: '"$TAG"'/' docker-compose.yml
grep -n -A3 '^  hbbs:' docker-compose.yml
echo "== 4. nginx WebSocket (IP reale + timeout)"
cp "$SNIP" "$SNIP.bak-$(date +%F-%H%M%S)"
grep -q 'X-Real-IP' "$SNIP" || sed -i 's|^\(\s*\)proxy_pass http://127.0.0.1:2111\([89]\);|&\n\1proxy_set_header X-Real-IP $remote_addr;|' "$SNIP"
grep -q 'proxy_read_timeout' "$SNIP" || sed -i 's|^\(\s*\)proxy_pass http://127.0.0.1:2111\([89]\);|&\n\1proxy_read_timeout 120s;|' "$SNIP"
cat "$SNIP"
nginx -t && systemctl reload nginx
echo "== 5. Riavvio hbbs"; docker compose up -d hbbs; sleep 5
docker ps --filter name=fortlink-hbbs --format '{{.Names}}  {{.Image}}  {{.Status}}'
docker logs --since 1m fortlink-hbbs 2>&1 | grep -E 'Listening|Key:|error' | head
echo "== FATTO. Per tornare indietro: bash $DIR/ripristina.sh $SRV/$BK"
