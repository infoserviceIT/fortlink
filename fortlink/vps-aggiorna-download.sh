#!/usr/bin/env bash
# FortLink - aggiorna i download e la landing su fortlink.infoservicelab.it
# Da lanciare sulla VPS come root:
#   curl -fsSL https://raw.githubusercontent.com/infoserviceIT/fortlink/master/fortlink/vps-aggiorna-download.sh | sudo bash
# Opzioni (variabili d'ambiente): PROVA=1 mostra cosa farebbe senza modificare nulla.
set -euo pipefail

REPO="infoserviceIT/fortlink"
RAW="https://raw.githubusercontent.com/$REPO/master/fortlink"
STAMP="$(date +%Y%m%d-%H%M%S)"
PROVA="${PROVA:-0}"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

[ "$(id -u)" = 0 ] || { echo "Lancia come root (sudo)."; exit 1; }
command -v python3 >/dev/null || { echo "Serve python3"; exit 1; }

echo "== 1. Leggo la configurazione di nginx =="
NGX_CONT=""
if command -v nginx >/dev/null 2>&1 && nginx -T >"$WORK/nginx.txt" 2>/dev/null; then
  echo "nginx sul sistema host"
else
  NGX_CONT="$(docker ps --format '{{.Names}} {{.Image}}' | awk 'tolower($0) ~ /nginx/ {print $1; exit}')"
  [ -n "$NGX_CONT" ] || { echo "nginx non trovato (né host né Docker)"; exit 1; }
  docker exec "$NGX_CONT" nginx -T >"$WORK/nginx.txt" 2>/dev/null
  docker inspect "$NGX_CONT" --format '{{range .Mounts}}{{.Destination}}|{{.Source}}{{"\n"}}{{end}}' >"$WORK/mounts.txt"
  echo "nginx nel container Docker: $NGX_CONT"
fi

echo "== 2. Cerco i file di /scarica/* e la landing =="
python3 - "$WORK" <<'PY'
import re, sys, os, json
work = sys.argv[1]
conf = open(f"{work}/nginx.txt", errors="replace").read()
mounts = []
if os.path.exists(f"{work}/mounts.txt"):
    for l in open(f"{work}/mounts.txt"):
        if "|" in l:
            d, s = l.strip().split("|", 1)
            mounts.append((d.rstrip("/"), s.rstrip("/")))
    mounts.sort(key=lambda m: -len(m[0]))
def host(p):
    for d, s in mounts:
        if p == d or p.startswith(d + "/"):
            return s + p[len(d):]
    return p
# blocchi server di fortlink.infoservicelab.it
blocks = re.split(r'\n\s*server\s*\{', conf)
srv = [b for b in blocks if 'fortlink.infoservicelab.it' in b]
text = "\n".join(srv) if srv else conf
res = {"files": {}, "landing": None}
for m in re.finditer(r'location\s+(=\s*|\^~\s*)?(/scarica/[\w\-\.]+)\s*\{(.*?)\}', text, re.S):
    name = m.group(2).split("/")[-1]; body = m.group(3)
    a = re.search(r'\balias\s+([^;]+);', body)
    if a:
        res["files"][name] = host(a.group(1).strip().strip('"'))
roots = re.findall(r'location\s+/\s*\{[^}]*?\broot\s+([^;]+);', text, re.S) or re.findall(r'^\s*root\s+([^;]+);', text, re.M)
for r in roots:
    p = host(r.strip().strip('"')) + "/index.html"
    if os.path.exists(p):
        res["landing"] = p; break
json.dump(res, open(f"{work}/map.json", "w"), indent=1)
print(json.dumps(res, indent=1))
PY

python3 -c "import json,sys; m=json.load(open('$WORK/map.json')); sys.exit(0 if m['files'] else 1)" || {
  echo "Non ho trovato i file /scarica/* nella configurazione nginx."
  echo "Incolla a Claude l'output di:  grep -n -A6 scarica $WORK/nginx.txt"
  grep -n -A6 scarica "$WORK/nginx.txt" || true
  trap - EXIT; exit 1; }

echo "== 3. Cerco gli installer nelle release fortlink-* (la piu' recente per ogni file) =="
curl -fsSL "https://api.github.com/repos/$REPO/releases?per_page=30" -o "$WORK/release.json"
python3 - "$WORK" <<'PY'
import json, re, sys
work = sys.argv[1]
rels = [r for r in json.load(open(f"{work}/release.json")) if r["tag_name"].startswith("fortlink-") and r["tag_name"] != "fortlink-latest"]
rels.sort(key=lambda r: r["created_at"], reverse=True)
names = {}
tag_di = {}
for r in rels:  # dalla piu' recente: la prima occorrenza vince
    for a in r["assets"]:
        if a["name"] not in names:
            names[a["name"]] = a["browser_download_url"]
            tag_di[a["browser_download_url"]] = r["tag_name"]
# aggiornamento automatico: build FortLink da annunciare ai client = release dell'installer
# Windows pubblicato, solo se contiene i metadati firmati (rustdesk-update.json + .sig)
firmate = {r["tag_name"] for r in rels if {"rustdesk-update.json", "rustdesk-update.json.sig"} <= {a["name"] for a in r["assets"]}}
want = {  # nome /scarica  ->  regex sul nome dell'asset (in ordine di preferenza)
 "assistenza-windows": [r"-x86_64\.exe$"],
 "windows-arm":        [r"-aarch64\.exe$"],
 "mac-apple-silicon":  [r"-aarch64\.dmg$"],
 "mac-intel":          [r"-x86_64\.dmg$"],
 "android":            [r"-universal-signed\.apk$", r"-universal\.apk$"],
 "linux-deb":          [r"^fortlink-.*-x86_64\.deb$", r"-x86_64\.deb$"],
 "linux-appimage":     [r"^fortlink-.*-x86_64\.AppImage$", r"-x86_64\.AppImage$"],
}
# Linux (10/12/2026): pacchetti FortLink rinominati, pubblicati in <landing>/linux/ con nomi fissi
# (li scarica installa-linux.sh). Dalla release piu' recente che li contiene.
want_linux = {
 "fortlink-amd64.deb":         r"^fortlink-.*-x86_64\.deb$",
 "fortlink-arm64.deb":         r"^fortlink-.*-aarch64\.deb$",
 "fortlink-x86_64.rpm":        r"^fortlink-.*\.x86_64\.rpm$",
 "fortlink-aarch64.rpm":       r"^fortlink-.*\.aarch64\.rpm$",
 "fortlink-x86_64-suse.rpm":   r"^fortlink-.*\.x86_64-suse\.rpm$",
 "fortlink-aarch64-suse.rpm":  r"^fortlink-.*\.aarch64-suse\.rpm$",
 "fortlink-x86_64.AppImage":   r"^fortlink-.*-x86_64\.AppImage$",
 "fortlink-aarch64.AppImage":  r"^fortlink-.*-aarch64\.AppImage$",
}
sel_linux = {}
for k, pat in want_linux.items():
    for r in rels:
        hit = [a for a in r["assets"] if re.search(pat, a["name"])]
        if hit:
            sel_linux[k] = hit[0]["browser_download_url"]; break
json.dump(sel_linux, open(f"{work}/sel_linux.json", "w"), indent=1)
for k, v in sel_linux.items(): print(f"  linux/{k:26s} <- {v.rsplit('/',2)[-2]}/{v.rsplit('/',1)[-1]}")
sel = {}
for k, pats in want.items():
    for p in pats:
        hit = sorted(n for n in names if re.search(p, n) and "sciter" not in n)
        if hit:
            sel[k] = names[hit[-1]]; break
json.dump(sel, open(f"{work}/sel.json", "w"), indent=1)
annuncio = None
w = sel.get("assistenza-windows")
if w and tag_di.get(w) in firmate and re.fullmatch(r"fortlink-b\d+", tag_di[w]):
    annuncio = int(tag_di[w][len("fortlink-b"):])
json.dump({"build": annuncio}, open(f"{work}/annuncio.json", "w"))
print(f"  aggiornamento automatico: {'build ' + str(annuncio) if annuncio else 'nessuna build firmata da annunciare'}")
for k, v in sel.items(): print(f"  {k:20s} <- {v.rsplit('/',1)[-1]}")
missing = [k for k in want if k not in sel]
if missing: print("  (non ancora nella release, restano i file attuali:", ", ".join(missing), ")")
PY

echo "== 4. Sostituisco i file (backup *.bak-$STAMP) =="
python3 - "$WORK" "$STAMP" "$PROVA" <<'PY'
import json, sys, os, shutil, subprocess
work, stamp, prova = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
m = json.load(open(f"{work}/map.json")); sel = json.load(open(f"{work}/sel.json"))
for name, url in sel.items():
    dest = m["files"].get(name)
    if not dest:
        print(f"  {name}: nessun percorso in nginx, salto"); continue
    if prova:
        print(f"  [PROVA] {dest} <- {url}"); continue
    tmp = dest + ".new"
    subprocess.run(["curl", "-fsSL", "-o", tmp, url], check=True)
    if os.path.getsize(tmp) < 1_000_000:
        os.remove(tmp); raise SystemExit(f"{name}: file scaricato troppo piccolo, interrompo")
    if os.path.exists(dest): shutil.copy2(dest, f"{dest}.bak-{stamp}")
    os.replace(tmp, dest); os.chmod(dest, 0o644)
    print(f"  OK {name}: {dest} ({os.path.getsize(dest)//1048576} MB)")
PY

echo "== 5. Aggiorno la landing =="
LANDING="$(python3 -c "import json; print(json.load(open('$WORK/map.json'))['landing'] or '')")"
if [ -n "$LANDING" ]; then
  curl -fsSL "$RAW/landing/index.html" -o "$WORK/index.html"
  curl -fsSL "$RAW/icon.svg" -o "$WORK/fortlink-icon.svg"
  if [ "$PROVA" = 1 ]; then echo "  [PROVA] $LANDING"; else
    cp -p "$LANDING" "$LANDING.bak-$STAMP"
    # Linux: pacchetti in <landing>/linux/ e script di installazione (10/12/2026)
    python3 - "$WORK" "$(dirname "$LANDING")" <<'PY'
import json, os, subprocess, sys
work, root = sys.argv[1], sys.argv[2]
sel = json.load(open(f"{work}/sel_linux.json"))
d = os.path.join(root, "linux"); os.makedirs(d, exist_ok=True); os.chmod(d, 0o755)
for nome, url in sel.items():
    dest = os.path.join(d, nome); tmp = dest + ".new"
    subprocess.run(["curl", "-fsSL", "-o", tmp, url], check=True)
    if os.path.getsize(tmp) < 1_000_000:
        os.remove(tmp); raise SystemExit(f"{nome}: file scaricato troppo piccolo, interrompo")
    os.replace(tmp, dest); os.chmod(dest, 0o644)
    print(f"  OK linux/{nome} ({os.path.getsize(dest)//1048576} MB)")
PY
    curl -fsSL "$RAW/installa-linux.sh" -o "$WORK/installa-linux.sh"
    bash -n "$WORK/installa-linux.sh"
    install -m 644 "$WORK/installa-linux.sh" "$(dirname "$LANDING")/installa-linux.sh"
    # impronte SHA-256 dei file effettivamente pubblicati (sicurezza 5)
    python3 - "$WORK" "$(dirname "$LANDING")" <<'PY'
import hashlib, html, json, os, sys
work, root = sys.argv[1], sys.argv[2]
m = json.load(open(f"{work}/map.json"))
nomi = {"assistenza-windows": "Windows", "windows-arm": "Windows ARM", "mac-apple-silicon": "Mac Apple Silicon",
        "mac-intel": "Mac Intel", "android": "Android", "linux-deb": "Linux .deb", "linux-appimage": "Linux AppImage"}
righe, testo = [], []
voci = [(etichetta, m["files"].get(k)) for k, etichetta in nomi.items()]
ld = os.path.join(root, "linux")
if os.path.isdir(ld):
    voci += [("Linux " + n[len("fortlink-"):], os.path.join(ld, n)) for n in sorted(os.listdir(ld)) if n.startswith("fortlink-")]
for etichetta, f in voci:
    if not f or not os.path.isfile(f): continue
    h = hashlib.sha256()
    with open(f, "rb") as fh:
        for b in iter(lambda: fh.read(1 << 20), b""): h.update(b)
    nome = os.path.relpath(f, root) if f.startswith(ld + os.sep) else os.path.basename(f)
    righe.append(f'<tr><td>{html.escape(etichetta)}</td><td><code>{html.escape(nome)}</code></td><td><code>{h.hexdigest()}</code></td></tr>')
    testo.append(f"{h.hexdigest()}  {nome}")
tab = '<table style="width:100%;border-collapse:collapse;font-size:12px"><tr><th align="left">Sistema</th><th align="left">File</th><th align="left">SHA-256</th></tr>' + "".join(righe) + "</table>"
p = f"{work}/index.html"
s = open(p, encoding="utf-8").read().replace("<!--SHA256-->", tab)
open(p, "w", encoding="utf-8").write(s)
open(f"{root}/SHA256SUMS.txt", "w").write("\n".join(testo) + "\n")
os.chmod(f"{root}/SHA256SUMS.txt", 0o644)
print(f"  SHA-256 calcolati per {len(righe)} file")
PY
    install -m 644 "$WORK/index.html" "$LANDING"
    install -m 644 "$WORK/fortlink-icon.svg" "$(dirname "$LANDING")/fortlink-icon.svg"
    echo "  OK $LANDING"
  fi
else
  echo "  index.html della landing non trovato: aggiornala a mano"
fi
echo "== 6. Annuncio aggiornamento automatico (aggiornamenti/ultima.json) =="
if [ -n "$LANDING" ]; then
  B=$(python3 -c "import json; print(json.load(open('$WORK/annuncio.json'))['build'] or '')")
  D="$(dirname "$LANDING")/aggiornamenti"
  if [ -z "$B" ]; then echo "  nessuna build firmata: annuncio invariato"
  elif [ "$PROVA" = 1 ]; then echo "  [PROVA] $D/ultima.json -> build $B"
  else
    mkdir -p "$D"
    printf '{"build":%s,"versione":"1.0.%s","pubblicata":"%s"}\n' "$B" "$B" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$D/ultima.json.tmp"
    chmod 644 "$D/ultima.json.tmp"; mv "$D/ultima.json.tmp" "$D/ultima.json"
    echo "  OK i client FortLink installati (Windows, Mac, Linux deb/rpm) si aggiorneranno a FortLink 1.0.$B (entro 24 ore, a sessioni chiuse)"
  fi
fi
echo "Fatto. Prova: https://fortlink.infoservicelab.it/"
