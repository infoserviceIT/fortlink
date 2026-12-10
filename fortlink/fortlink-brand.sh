#!/usr/bin/env bash
# FortLink - applica branding e configurazione a un sorgente RustDesk.
# Uso: ./fortlink-brand.sh <cartella-sorgente-rustdesk> <cartella-branding>
# Richiede: rsvg-convert, ImageMagick (convert), sed, python3
set -euo pipefail

SRC="${1:?cartella sorgente RustDesk}"
BR="${2:?cartella branding (con icon.svg)}"

APP_NAME="FortLink"
ID_SERVER="fortlink.infoservicelab.it"
PUB_KEY="VKrZNULB0xERO79HUApQDY6SYz4AoRuOGGF2F0a4+eQ="
API_SERVER="https://fortlink.infoservicelab.it"
ANDROID_APP_ID="it.infoservicelab.fortlink"
# chiave pubblica ed25519 degli aggiornamenti FortLink (la privata e' solo nei Secrets di GitHub)
UPDATE_PUBKEY="188, 93, 37, 102, 67, 176, 42, 140, 146, 144, 122, 15, 224, 117, 128, 10, 112, 97, 220, 25, 210, 97, 148, 156, 103, 58, 243, 64, 192, 84, 119, 25"

BR="$(cd "$BR" && pwd)"; cd "$SRC"
ICON="$BR/icon.svg"
TMP="$(mktemp -d)"
png() { rsvg-convert -w "$1" -h "$1" "$ICON" -o "$2"; }

echo "== 1. Configurazione integrata (src/common.rs, da fortlink/common-fortlink.rs) =="
# il blocco contiene server, chiave, API e nome: se cambiano, modificare fortlink/common-fortlink.rs
python3 - "$BR/common-fortlink.rs" "$API_SERVER" <<'PY'
import sys
blocco, api = open(sys.argv[1]).read(), sys.argv[2]
p = 'src/common.rs'
s = open(p).read()
if 'fn apply_fortlink_builtin' not in s:
    a = 'pub fn load_custom_client() {\n'
    b = 'pub fn read_custom_client(config: &str) {\n'
    assert s.count(a) == 1 and s.count(b) == 1, "punti di aggancio non trovati in common.rs"
    s = s.replace(a, blocco + a + '    apply_fortlink_builtin();\n', 1)
    s = s.replace(b, b + '    apply_fortlink_builtin();\n', 1)
s = s.replace('"https://admin.rustdesk.com".to_owned()', f'"{api}".to_owned()')
open(p, 'w').write(s)
PY
grep -q "apply_fortlink_builtin();" src/common.rs || { echo "ERRORE: patch common.rs fallita"; exit 1; }

echo "== 2. Icone res/ =="
for s in 32 64 128; do png $s res/${s}x${s}.png; done
png 256 res/128x128@2x.png
png 1024 res/icon.png
png 1024 res/mac-icon.png
for s in 16 24 32 48 64 128 256; do png $s "$TMP/i$s.png"; done
convert "$TMP"/i16.png "$TMP"/i24.png "$TMP"/i32.png "$TMP"/i48.png "$TMP"/i64.png "$TMP"/i128.png "$TMP"/i256.png res/icon.ico
convert "$TMP"/i16.png "$TMP"/i24.png "$TMP"/i32.png "$TMP"/i48.png res/tray-icon.ico
cp res/icon.ico flutter/windows/runner/resources/app_icon.ico
cp "$ICON" res/icon.svg 2>/dev/null || true
cp "$ICON" res/scalable.svg
cp "$ICON" flutter/assets/icon.svg
[ -f flutter/assets/logo.svg ] && cp "$ICON" flutter/assets/logo.svg || true

echo "== 3. Icone Android =="
declare -A DP=([mdpi]=48 [hdpi]=72 [xhdpi]=96 [xxhdpi]=144 [xxxhdpi]=192)
declare -A FG=([mdpi]=108 [hdpi]=162 [xhdpi]=216 [xxhdpi]=324 [xxxhdpi]=432)
for d in "${!DP[@]}"; do
  R=flutter/android/app/src/main/res/mipmap-$d
  png ${DP[$d]} $R/ic_launcher.png
  png ${DP[$d]} $R/ic_launcher_round.png
  # foreground adattivo: icona al 66% centrata su trasparente
  inner=$(( FG[$d] * 66 / 100 ))
  png $inner "$TMP/fg.png"
  convert -size ${FG[$d]}x${FG[$d]} xc:none "$TMP/fg.png" -gravity center -composite $R/ic_launcher_foreground.png
done
sed -i "s|android:label=\"RustDesk\"|android:label=\"$APP_NAME\"|; s|android:label=\"RustDesk Input\"|android:label=\"$APP_NAME Input\"|" flutter/android/app/src/main/AndroidManifest.xml
sed -i "s|applicationId \"com.carriez.flutter_hbb\"|applicationId \"$ANDROID_APP_ID\"|" flutter/android/app/build.gradle

echo "== 4. Icone iOS / macOS =="
for f in flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png flutter/macos/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do
  [ -f "$f" ] || continue
  w=$(python3 -c "from PIL import Image;print(Image.open('$f').size[0])")
  png "$w" "$f"
done
# iOS non accetta trasparenza nell'icona 1024: appiattisce su blu
f=flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png
[ -f "$f" ] && convert "$f" -background "#1B3466" -alpha remove -alpha off "$f"
sed -i "s|^PRODUCT_NAME = RustDesk|PRODUCT_NAME = $APP_NAME|" flutter/macos/Runner/Configs/AppInfo.xcconfig
sed -i "s|RustDesk.app|$APP_NAME.app|g; s|Contents/MacOS/RustDesk|Contents/MacOS/$APP_NAME|g" .github/workflows/flutter-build.yml
sed -i "s|Products/Release/RustDesk.app|Products/Release/$APP_NAME.app|g" build.py

echo "== 5. Metadati Windows =="
RC=flutter/windows/runner/Runner.rc
[ -f "$RC" ] && sed -i "s|\"RustDesk\"|\"$APP_NAME\"|g; s|VALUE \"FileDescription\", \".*\"|VALUE \"FileDescription\", \"$APP_NAME\"|; s|VALUE \"ProductName\", \".*\"|VALUE \"ProductName\", \"$APP_NAME\"|; s|VALUE \"CompanyName\", \".*\"|VALUE \"CompanyName\", \"Infoservice\"|" "$RC"

echo "== 6. Workflow: niente build notturne automatiche nel fork =="
sed -i '/^  schedule:/,/^    - cron:.*/d' .github/workflows/flutter-nightly.yml

echo "== 7. Windows: rinomina rustdesk.exe in $APP_NAME.exe anche alla prima installazione =="
python3 - <<'PY'
p = 'src/platform/windows.rs'
s = open(p).read()
if '{copy_exe}\n{rename_exe}\nreg add {subkey} /f\n' not in s:
    a = 'md \\"{path}\\"\n{copy_exe}\nreg add {subkey} /f\n'
    b = '        copy_exe = copy_exe_cmd(&src_exe, &exe, &path)?,\n        import_config = get_import_config(&exe),\n'
    assert s.count(a) == 1 and s.count(b) == 1, "install_me cambiato upstream: controllare a mano"
    s = s.replace(a, 'md \\"{path}\\"\n{copy_exe}\n{rename_exe}\nreg add {subkey} /f\n', 1)
    s = s.replace(b, b.replace('        import_config', '        rename_exe = rename_exe_cmd(&src_exe, &path)?,\n        import_config'), 1)
    open(p, 'w').write(s)
PY

echo "== 8. macOS: AppIcon.icns e firma ad-hoc dopo la copia del servizio =="
# icona macOS: corpo 824/1024 centrato su trasparente (griglia Apple)
png 824 "$TMP/mac824.png"
python3 - "$TMP/mac824.png" flutter/macos/Runner/AppIcon.icns <<'PY'
import sys
from PIL import Image
body = Image.open(sys.argv[1]).convert("RGBA")
im = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
im.paste(body, (100, 100), body)
im.save(sys.argv[2], format="ICNS", sizes=[(16,16),(32,32),(64,64),(128,128),(256,256),(512,512),(1024,1024)])
PY
# senza certificato Apple la firma automatica si rompe quando build.py copia "service"
# nel bundle: su Apple Silicon l'app viene chiusa all'avvio. Firma ad-hoc prima del dmg.
python3 - <<'PY'
p = '.github/workflows/flutter-build.yml'
s = open(p).read()
mark = '          create-dmg --icon "FortLink.app" 200 190 --hide-extension "FortLink.app" --window-size 800 400 --app-drop-link 600 185 rustdesk-${{ env.VERSION }}-${{ matrix.job.arch }}.dmg'
sign = '          codesign --force --deep --sign - ./flutter/build/macos/Build/Products/Release/FortLink.app\n          codesign --verify --deep --strict ./flutter/build/macos/Build/Products/Release/FortLink.app\n'
if 'codesign --force --deep --sign - ./flutter' not in s:
    assert s.count(mark) == 1, "step create unsigned dmg cambiato upstream"
    s = s.replace(mark, sign + mark, 1)
    open(p, 'w').write(s)
PY

echo "== 9. Aggiornamento automatico FortLink (chiave di firma e release propri) =="
python3 - "$UPDATE_PUBKEY" <<'PY'
import re, sys
pk = sys.argv[1]
def sub(path, old, new, count=1):
    s = open(path).read()
    if new in s:
        return
    assert s.count(old) == count, f"{path}: punto non trovato ({old[:60]!r}) - controllare a mano"
    s = s.replace(old, new)
    open(path, 'w').write(s)

# 9a. il client accetta solo metadati firmati con la chiave FortLink
p = 'src/update_metadata.rs'
s = open(p).read()
if pk not in s:
    s2 = re.sub(r'(key_id: "2026-ed25519-main",\s*algorithm: SIGNATURE_ALGORITHM,\s*public_key: \[)[^\]]*(\])',
                lambda m: m.group(1) + "\n        " + pk + ",\n    " + m.group(2), s, count=1, flags=re.S)
    assert s2 != s, "chiave di aggiornamento non trovata in update_metadata.rs"
    open(p, 'w').write(s2)

# 9b. release FortLink su GitHub
sub('src/updater/artifact.rs',
    '"https://github.com/rustdesk/rustdesk/releases/download/{release_id}/"',
    '"https://github.com/infoserviceIT/fortlink/releases/download/{release_id}/"')
sub('src/common.rs',
    '        ["rustdesk", "rustdesk", "releases", "tag", release_id] => *release_id,\n',
    '        ["infoserviceIT", "fortlink", "releases", "tag", release_id] => *release_id,\n'
    '        ["rustdesk", "rustdesk", "releases", "tag", release_id] => *release_id,\n')

# 9c. versioni FortLink "fortlink-b<N>" -> "0.0.<N>" (firmata cosi' nei metadati)
sub('src/common.rs',
    "pub(crate) fn display_version_from_release_id(release_id: &str) -> ResultType<String> {\n",
    "pub(crate) fn display_version_from_release_id(release_id: &str) -> ResultType<String> {\n"
    "    if let Some(n) = release_id.strip_prefix(\"fortlink-b\") {\n"
    "        let n: u16 = n.parse()?;\n"
    "        if n == 0 {\n"
    "            bail!(\"Release id has invalid FortLink build: {}\", release_id);\n"
    "        }\n"
    "        return Ok(format!(\"0.0.{}\", n));\n"
    "    }\n")

# 9d. controllo versione dal server Infoservice (anche per il client personalizzato)
sub('src/common.rs',
    "pub fn check_software_update() {\n    if is_custom_client() {\n        return;\n    }\n",
    "pub fn check_software_update() {\n")
sub('src/common.rs',
    "std::thread::spawn(move || allow_err!(do_check_software_update()));",
    "std::thread::spawn(move || allow_err!(fortlink_check_update()));")
sub('src/updater.rs', "    do_check_software_update()?;\n", "    crate::common::fortlink_check_update()?;\n")
sub('src/updater.rs', "if let Err(e) = do_check_software_update() {", "if let Err(e) = crate::common::fortlink_check_update() {")
sub('src/updater.rs', "use crate::common::do_check_software_update;\n", "#[allow(unused_imports)]\nuse crate::common::do_check_software_update;\n")
PY

# 9e. numero di build FortLink scritto nel client in compilazione
grep -q 'FORTLINK_BUILD:' .github/workflows/flutter-build.yml || \
  sed -i '0,/^env:$/s//env:\n  FORTLINK_BUILD: "${{ github.run_number }}"/' .github/workflows/flutter-build.yml
grep -q 'FORTLINK_BUILD:' .github/workflows/flutter-build.yml || { echo "ERRORE: FORTLINK_BUILD non inserito"; exit 1; }

echo "== 10. Linux: titolo e icona della finestra (i pacchetti li rinomina linux-ripacchetta.sh) =="
F=flutter/linux/my_application.cc
sed -i 's|gtk_icon_theme_load_icon(theme, "rustdesk", icons\[i\]|gtk_icon_theme_load_icon(theme, "fortlink", icons[i]|; s|gtk_header_bar_set_title(header_bar, "rustdesk");|gtk_header_bar_set_title(header_bar, "FortLink");|; s|gtk_window_set_title(window, "rustdesk");|gtk_window_set_title(window, "FortLink");|' "$F"
grep -q 'gtk_window_set_title(window, "FortLink");' "$F" || { echo "ERRORE: my_application.cc cambiato upstream"; exit 1; }

rm -rf "$TMP"
echo "OK - branding $APP_NAME applicato."
