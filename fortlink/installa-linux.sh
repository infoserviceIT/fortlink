#!/bin/bash
# FortLink - installazione su Linux (10/12/2026)
#   curl -fsSL https://fortlink.infoservicelab.it/installa-linux.sh | sudo bash
#   curl -fsSL https://fortlink.infoservicelab.it/installa-linux.sh | sudo bash -s -- CODICE
# CODICE = codice di installazione della Console FortLink (10 caratteri): il PC compare nel
# portale gia' assegnato all'azienda/sede del codice. Senza codice lo script lo chiede; con
# Invio si installa senza assegnazione (il PC andra' assegnato a mano nel portale).
# Riconosce la distribuzione: Debian/Ubuntu (.deb), Fedora/RHEL/Rocky/Alma (.rpm),
# openSUSE/SLES (.rpm SUSE); le altre ricevono l'AppImage (senza servizio, solo assistenza
# presidiata). Il pacchetto viene controllato con l'impronta SHA-256 pubblicata sulla landing.
# Opzioni: FORTLINK_FORMATO=deb|rpm|suse|appimage per forzare il formato.
set -euo pipefail

BASE="${FORTLINK_BASE:-https://fortlink.infoservicelab.it}"
CODICE="${1:-${FORTLINK_CODICE:-}}"

esci() { echo ""; echo "FortLink non installato: $1"; exit 1; }
[ "$(id -u)" = 0 ] || esci "lancia il comando con sudo"
command -v curl >/dev/null || esci "serve curl"
command -v sha256sum >/dev/null || esci "serve sha256sum (coreutils)"

valido() { [[ "$1" =~ ^[A-Z0-9]{10}$ ]] && [[ "$1" =~ [0-9] ]]; }
CODICE="$(printf '%s' "$CODICE" | tr -d ' \t\r\n' | tr 'a-z' 'A-Z')"
if [ -z "$CODICE" ] && [ -s /etc/fortlink/codice ]; then
	CODICE="$(tr -d ' \t\r\n' < /etc/fortlink/codice | tr 'a-z' 'A-Z')"
	echo "Codice di installazione gia' presente: $CODICE"
fi
if [ -z "$CODICE" ] && { exec 3</dev/tty; } 2>/dev/null; then
	while :; do
		printf "Codice di installazione FortLink (10 caratteri, Invio per nessuno): " >/dev/tty
		read -r CODICE <&3 || CODICE=""
		CODICE="$(printf '%s' "$CODICE" | tr -d ' \t\r\n' | tr 'a-z' 'A-Z')"
		[ -z "$CODICE" ] && break
		valido "$CODICE" && break
		echo "Codice non valido: sono 10 lettere e numeri (es. K7Q29XMB4T)." >/dev/tty
	done
	exec 3<&-
fi
[ -z "$CODICE" ] || valido "$CODICE" || esci "codice di installazione non valido: $CODICE"

case "$(uname -m)" in
	x86_64|amd64) DA=amd64; RA=x86_64 ;;
	aarch64|arm64) DA=arm64; RA=aarch64 ;;
	*) esci "processore non supportato: $(uname -m)" ;;
esac

FORMATO="${FORTLINK_FORMATO:-}"
if [ -z "$FORMATO" ]; then
	if command -v apt-get >/dev/null && command -v dpkg >/dev/null; then FORMATO=deb
	elif command -v zypper >/dev/null; then FORMATO=suse
	elif command -v dnf >/dev/null || command -v yum >/dev/null; then FORMATO=rpm
	else FORMATO=appimage; fi
fi
case "$FORMATO" in
	deb) FILE="fortlink-$DA.deb" ;;
	rpm) FILE="fortlink-$RA.rpm" ;;
	suse) FILE="fortlink-$RA-suse.rpm" ;;
	appimage) FILE="fortlink-$RA.AppImage" ;;
	*) esci "formato sconosciuto: $FORMATO" ;;
esac

T="$(mktemp -d /tmp/fortlink.XXXXXX)"; trap 'rm -rf "$T"' EXIT
chmod 755 "$T"
echo "Scarico $FILE ..."
curl -fSL --progress-bar -m 1800 "$BASE/linux/$FILE" -o "$T/$FILE" || esci "download non riuscito ($BASE/linux/$FILE)"
ATTESA="$(curl -fsSL -m 60 "$BASE/SHA256SUMS.txt" | awk -v n="linux/$FILE" '$2==n {print tolower($1); exit}')"
VERA="$(sha256sum "$T/$FILE" | awk '{print tolower($1)}')"
[ -n "$ATTESA" ] || esci "impronta SHA-256 di $FILE non pubblicata su $BASE/SHA256SUMS.txt"
[ "$ATTESA" = "$VERA" ] || esci "l'impronta SHA-256 non corrisponde (attesa $ATTESA, scaricata $VERA)"
echo "Impronta SHA-256 verificata."

# il codice va scritto prima dell'installazione: il servizio lo legge all'avvio
mkdir -p /etc/fortlink
if [ -n "$CODICE" ]; then
	printf '%s\n' "$CODICE" > /etc/fortlink/codice
	chmod 644 /etc/fortlink/codice
fi

case "$FORMATO" in
	deb)
		export DEBIAN_FRONTEND=noninteractive
		apt-get update -q || true
		apt-get install -y "$T/$FILE" || esci "installazione del pacchetto non riuscita"
		;;
	rpm)
		if command -v dnf >/dev/null; then dnf install -y "$T/$FILE" || esci "installazione del pacchetto non riuscita"
		else yum install -y "$T/$FILE" || esci "installazione del pacchetto non riuscita"; fi
		;;
	suse)
		zypper --non-interactive install --allow-unsigned-rpm "$T/$FILE" || esci "installazione del pacchetto non riuscita"
		;;
	appimage)
		install -d -m 755 /opt/fortlink
		install -m 755 "$T/$FILE" /opt/fortlink/FortLink.AppImage
		ln -sf /opt/fortlink/FortLink.AppImage /usr/local/bin/fortlink
		install -d /usr/share/applications
		cat > /usr/share/applications/fortlink.desktop <<'DESK'
[Desktop Entry]
Name=FortLink
Comment=Assistenza remota Infoservice
Exec=/opt/fortlink/FortLink.AppImage %u
Terminal=false
Type=Application
Categories=Network;RemoteAccess;
DESK
		echo ""
		echo "FortLink installato in /opt/fortlink (AppImage): si apre dal menu o con il comando fortlink."
		echo "Su questa distribuzione FortLink non gira come servizio: serve per l'assistenza con"
		echo "l'utente presente. Se manca FUSE: installa il pacchetto fuse/libfuse2."
		exit 0
		;;
esac

# installazione gia' presente e codice nuovo: il servizio deve rileggerlo
if [ -n "$CODICE" ] && [ -d /run/systemd/system ]; then systemctl restart fortlink 2>/dev/null || true; fi

ID=""
for _ in $(seq 1 30); do
	ID="$(fortlink --get-id 2>/dev/null | grep -oE "^[0-9]{6,12}$" | head -1 || true)"
	[ -n "$ID" ] && break
	sleep 1
done
echo ""
echo "FortLink installato come servizio (fortlink.service)."
[ -n "$ID" ] && echo "ID di questo computer: $ID"
if [ -n "$CODICE" ]; then
	echo "Codice di installazione $CODICE: il computer compare nel portale gia' assegnato."
else
	echo "Installato senza codice: il computer va assegnato al cliente dalla Console FortLink."
fi
