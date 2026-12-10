#!/usr/bin/env bash
# FortLink - rinomina i pacchetti Linux prodotti dal build RustDesk (10/12/2026).
# Uso: ./linux-ripacchetta.sh <cartella-con-i-rustdesk-*> <numero-build> <cartella-uscita>
#   rustdesk-V-ARCH.deb        -> fortlink-V-ARCH.deb       (pacchetto "fortlink", versione V-flN)
#   rustdesk-V-0.ARCH.rpm      -> fortlink-V-flN.ARCH.rpm   (Fedora/RHEL/Rocky/Alma)
#   rustdesk-V-0.ARCH-suse.rpm -> fortlink-V-flN.ARCH-suse.rpm
#   rustdesk-V-ARCH.AppImage   -> fortlink-V-ARCH.AppImage  (solo nome del file)
# Nel pacchetto: comando /usr/bin/fortlink, programma in /usr/share/fortlink, servizio systemd
# fortlink.service, configurazione /root/.config/fortlink, voce di menu e icona "FortLink".
# Restano interni (non visibili): la libreria lib/librustdesk.so e /usr/lib/rustdesk/libdrmtap.so,
# il cui percorso e' scritto nel programma.
# Il client sa di chiamarsi FortLink anche su Linux dalla build 16 (common-fortlink.rs).
# Richiede: dpkg-deb, rpmbuild, rpm2cpio, cpio
set -euo pipefail

IN="$(cd "${1:?cartella con i pacchetti rustdesk}" && pwd)"
BUILD="${2:?numero di build}"
mkdir -p "${3:?cartella di uscita}"; OUT="$(cd "$3" && pwd)"
REL="fl$BUILD"
LAVORO="$(mktemp -d)"; trap 'rm -rf "$LAVORO"' EXIT
shopt -s nullglob

SERVIZIO='[Unit]
Description=FortLink - assistenza remota Infoservice
Requires=network.target
After=systemd-user-sessions.service

[Service]
Type=simple
ExecStart=/usr/bin/fortlink --service
# ferma sia --tray sia --server
ExecStop=/usr/bin/pkill -f "fortlink --"
KillMode=mixed
TimeoutStopSec=30
User=root
LimitNOFILE=100000
Environment="PULSE_LATENCY_MSEC=60" "PIPEWIRE_LATENCY=1024/48000"

[Install]
WantedBy=multi-user.target
'

DESKTOP='[Desktop Entry]
Name=FortLink
GenericName=Assistenza remota
Comment=Assistenza remota Infoservice
Exec=fortlink %u
Icon=fortlink
Terminal=false
Type=Application
StartupNotify=true
Categories=Network;RemoteAccess;GTK;
Keywords=assistenza;remote-desktop;infoservice;fortlink;
Actions=new-window;
StartupWMClass=fortlink

[Desktop Action new-window]
Name=Nuova finestra
Exec=fortlink %u
'

DESKTOP_LINK='[Desktop Entry]
Name=FortLink
NoDisplay=true
MimeType=x-scheme-handler/fortlink;
TryExec=fortlink
Exec=fortlink %u
Icon=fortlink
Terminal=false
Type=Application
StartupNotify=false
StartupWMClass=fortlink
'

# shell comune agli script di installazione deb e rpm
MIGRA='# FortLink fino alla build 15 si installava come "rustdesk": si tengono ID e chiavi
if [ ! -e /root/.config/fortlink/FortLink.toml ] && [ -e /root/.config/rustdesk/RustDesk.toml ]; then
	mkdir -p /root/.config/fortlink
	cp -p /root/.config/rustdesk/RustDesk.toml /root/.config/fortlink/FortLink.toml || true
	[ -e /root/.config/rustdesk/RustDesk2.toml ] && cp -p /root/.config/rustdesk/RustDesk2.toml /root/.config/fortlink/FortLink2.toml || true
fi'
AVVIA='if [ -d /run/systemd/system ]; then
	mkdir -p /usr/lib/systemd/system
	cp /usr/share/fortlink/files/systemd/fortlink.service /usr/lib/systemd/system/fortlink.service
	[ -x /usr/bin/pkill ] || sed -i "s|/usr/bin/pkill|$(command -v pkill || echo pkill)|" /usr/lib/systemd/system/fortlink.service
	systemctl daemon-reload
	systemctl enable fortlink
	systemctl restart fortlink
fi
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q /usr/share/applications || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t /usr/share/icons/hicolor || true'
FERMA='if [ -d /run/systemd/system ]; then
	systemctl stop fortlink 2>/dev/null || true
	systemctl disable fortlink 2>/dev/null || true
fi
rm -f /usr/lib/systemd/system/fortlink.service /etc/systemd/system/fortlink.service'

# Rinomina l'albero installato (radice $1, gia' estratta da deb o rpm)
rinomina_albero() {
	local R="$1"
	[ -x "$R/usr/share/rustdesk/rustdesk" ] || { echo "ERRORE: $R/usr/share/rustdesk/rustdesk mancante"; exit 1; }
	mv "$R/usr/share/rustdesk" "$R/usr/share/fortlink"
	mv "$R/usr/share/fortlink/rustdesk" "$R/usr/share/fortlink/fortlink"
	rm -rf "$R/usr/share/fortlink/files"
	mkdir -p "$R/usr/share/fortlink/files/systemd"
	printf '%s' "$SERVIZIO" > "$R/usr/share/fortlink/files/systemd/fortlink.service"
	printf '#!/bin/sh\n' > "$R/usr/share/fortlink/files/polkit"; chmod 755 "$R/usr/share/fortlink/files/polkit"
	local d f
	for d in "$R"/usr/share/icons/hicolor/*/apps; do
		for f in "$d"/rustdesk.*; do mv "$f" "$d/fortlink.${f##*.}"; done
	done
	rm -f "$R"/usr/share/applications/rustdesk*.desktop
	mkdir -p "$R/usr/share/applications"
	printf '%s' "$DESKTOP" > "$R/usr/share/applications/fortlink.desktop"
	printf '%s' "$DESKTOP_LINK" > "$R/usr/share/applications/fortlink-link.desktop"
	rm -rf "$R/usr/lib/.build-id"
	if find "$R" -name '*rustdesk*' ! -path "$R/usr/lib/rustdesk*" ! -name 'librustdesk.so' | grep -q .; then
		echo "ERRORE: nomi rustdesk rimasti:"; find "$R" -name '*rustdesk*' ! -path "$R/usr/lib/rustdesk*" ! -name 'librustdesk.so'; exit 1
	fi
}

# ------------------------------------------------------------------ deb
for P in "$IN"/rustdesk-*.deb; do
	case "$P" in *sciter*) continue ;; esac
	N="$(basename "$P")"; NUOVO="fortlink-${N#rustdesk-}"
	echo "== $N -> $NUOVO"
	D="$LAVORO/deb"; rm -rf "$D"
	dpkg-deb -R "$P" "$D"
	rinomina_albero "$D"
	V="$(sed -n 's/^Version: //p' "$D/DEBIAN/control")"
	A="$(sed -n 's/^Architecture: //p' "$D/DEBIAN/control")"
	DIP="$(sed -n 's/^Depends: //p' "$D/DEBIAN/control")"
	RAC="$(sed -n 's/^Recommends: //p' "$D/DEBIAN/control")"
	cat > "$D/DEBIAN/control" <<EOF
Package: fortlink
Section: net
Priority: optional
Version: ${V}-${REL}
Architecture: $A
Maintainer: Infoservice <info@infoservicelab.it>
Homepage: https://fortlink.infoservicelab.it
Depends: $DIP
Recommends: $RAC
Conflicts: rustdesk, rustdesk-unattended-wayland
Replaces: rustdesk, rustdesk-unattended-wayland
Description: FortLink - assistenza remota Infoservice
 Client di assistenza remota di Infoservice, basato su RustDesk (AGPL-3.0).
 Sorgente: https://github.com/infoserviceIT/fortlink
EOF
	printf '#!/bin/bash\nset -e\ncase "$1" in\n\tinstall|upgrade)\n\t\tif [ -d /run/systemd/system ]; then systemctl stop fortlink 2>/dev/null || true; fi\n\t\t;;\nesac\nexit 0\n' > "$D/DEBIAN/preinst"
	printf '#!/bin/bash\nset -e\nif [ "$1" = configure ]; then\nln -sf /usr/share/fortlink/fortlink /usr/bin/fortlink\n%s\n%s\nfi\nexit 0\n' "$MIGRA" "$AVVIA" > "$D/DEBIAN/postinst"
	printf '#!/bin/bash\nset -e\ncase "$1" in\n\tremove|upgrade)\nrm -f /usr/bin/fortlink\n%s\n\t\t;;\nesac\nexit 0\n' "$FERMA" > "$D/DEBIAN/prerm"
	printf '#!/bin/bash\nset -e\nif [ "$1" = purge ]; then rm -rf /root/.config/fortlink /etc/fortlink || true; fi\nexit 0\n' > "$D/DEBIAN/postrm"
	chmod 755 "$D"/DEBIAN/{preinst,postinst,prerm,postrm}
	for s in preinst postinst prerm postrm; do bash -n "$D/DEBIAN/$s"; done
	( cd "$D" && find . -path ./DEBIAN -prune -o -type f -print0 | sort -z | xargs -0 md5sum | sed 's| \./| |' > DEBIAN/md5sums )
	dpkg-deb --root-owner-group -Zxz -b "$D" "$OUT/$NUOVO" >/dev/null
	dpkg-deb -f "$OUT/$NUOVO" Package Version Architecture
done

# ------------------------------------------------------------------ rpm
for P in "$IN"/rustdesk-*.rpm; do
	N="$(basename "$P")"
	SUF=""; case "$N" in *-suse.rpm) SUF="-suse" ;; esac
	A="$(rpm -qp --qf '%{ARCH}' "$P" 2>/dev/null)"
	V="$(rpm -qp --qf '%{VERSION}' "$P" 2>/dev/null)"
	NUOVO="fortlink-$V-$REL.$A$SUF.rpm"
	echo "== $N -> $NUOVO"
	R="$LAVORO/rpm"; rm -rf "$R" "$LAVORO/rpmbuild"; mkdir -p "$R"
	( cd "$R" && rpm2cpio "$P" | cpio -idm --quiet )
	rinomina_albero "$R"
	lista() { rpm -qp "$1" "$P" 2>/dev/null | grep -v '^rpmlib(' | grep -v '^/bin/sh$' | sort -u | paste -sd, - | sed 's/,/, /g'; }
	REQ="$(lista --requires)"; REC="$(lista --recommends)"
	PRO="$(rpm -qp --provides "$P" 2>/dev/null | grep -v '^rustdesk' | sort -u | paste -sd, - | sed 's/,/, /g')"
	cat > "$LAVORO/fortlink.spec" <<EOF
Name:       fortlink
Version:    $V
Release:    $REL
Summary:    FortLink - assistenza remota Infoservice
License:    AGPL-3.0
URL:        https://fortlink.infoservicelab.it
Vendor:     Infoservice <info@infoservicelab.it>
AutoReqProv: no
Requires:   $REQ
Recommends: $REC
Provides:   $PRO
Conflicts:  rustdesk
Obsoletes:  rustdesk <= 1.5.3
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none

%description
Client di assistenza remota di Infoservice, basato su RustDesk (AGPL-3.0).
Sorgente: https://github.com/infoserviceIT/fortlink

%install
cp -a "$R/." "%{buildroot}/"

%files
/usr/share/fortlink
/usr/lib/rustdesk
/usr/share/icons/hicolor/*/apps/fortlink.*
/usr/share/applications/fortlink.desktop
/usr/share/applications/fortlink-link.desktop

%pre
if [ "\$1" -ge 2 ] && [ -d /run/systemd/system ]; then systemctl stop fortlink 2>/dev/null || true; fi

%post
ln -sf /usr/share/fortlink/fortlink /usr/bin/fortlink
$MIGRA
$AVVIA

%preun
if [ "\$1" = 0 ]; then
$FERMA
fi

%postun
if [ "\$1" = 0 ]; then
	rm -f /usr/bin/fortlink
	rmdir /usr/lib/rustdesk 2>/dev/null || true
fi
EOF
	rpmbuild -bb --target "$A" --define "_topdir $LAVORO/rpmbuild" --define "_rpmfilename %%{NAME}.rpm" "$LAVORO/fortlink.spec" >"$LAVORO/rpmbuild.log" 2>&1 || { tail -40 "$LAVORO/rpmbuild.log"; exit 1; }
	mv "$LAVORO/rpmbuild/RPMS/fortlink.rpm" "$OUT/$NUOVO"
	rpm -qp --qf '%{NAME} %{VERSION}-%{RELEASE} %{ARCH}\n' "$OUT/$NUOVO"
done

# ------------------------------------------------------------------ AppImage (portabile, senza servizio)
for P in "$IN"/rustdesk-*.AppImage; do
	N="$(basename "$P")"; NUOVO="fortlink-${N#rustdesk-}"
	echo "== $N -> $NUOVO"
	cp "$P" "$OUT/$NUOVO"; chmod 755 "$OUT/$NUOVO"
done

ls -l "$OUT"
