#!/usr/bin/env bash
# Crea l'APK Android di Nexus · Formato H.A.T. sui server di GitHub (progetto personale).
# Lo lancia da solo .github/workflows/apk.yml, in due tempi:
#   crea-apk.sh artwork   ingrandisce gli artwork (restano nella memoria interna di GitHub Actions, non in una release)
#   crea-apk.sh apk       costruisce l'app con dentro le immagini e mette solo l'APK nelle Releases
# La chiave di firma sta nel repository solo cifrata, con la password del secret FIRMA_PASSWORD.
set -euo pipefail
passo() { echo; echo "=== $1"; }

if [ "${1:-}" = artwork ]; then
if [ -z "${FIRMA_PASSWORD:-}" ]; then
  echo "::error::Manca la password della firma. Apri Settings > Secrets and variables > Actions > New repository secret, nome FIRMA_PASSWORD, scegli una password e rilancia Crea APK."
  exit 1
fi

passo "Sistema le cartelle"
mkdir -p www/carte/hd resources scripts
test -f index.html || { echo "Manca index.html: caricalo nel repository"; exit 1; }
cp index.html www/index.html
if [ -f ritagli.js ]; then cp ritagli.js www/ritagli.js; else echo "Manca ritagli.js: i soggetti delle Super e Secret Rare non resteranno fermi"; fi
for f in icon.png icon-only.png icon-foreground.png icon-background.png splash.png splash-dark.png; do if [ -f "$f" ]; then cp "$f" resources/; fi; done
cp scarica-carte.mjs migliora-artwork.py ingrandisci.onnx scripts/

passo "Installa Capacitor"
npm install --no-audit --no-fund

passo "Artwork già ingranditi nelle build precedenti"
mkdir -p artwork-hd
if [ -z "$(ls artwork-hd)" ] && gh release download artwork-hd --pattern artwork-hd.tar --dir /tmp --clobber 2>/dev/null; then tar -xf /tmp/artwork-hd.tar -C artwork-hd; fi
node -e 'const f=require("fs"),s=new Set(JSON.parse(f.readFileSync("carte-ids.json","utf8")).map(String));for(const n of f.readdirSync("artwork-hd"))if(!s.has(n.split(".")[0]))f.rmSync("artwork-hd/"+n)'
PRIMA=$(ls artwork-hd | wc -l); echo "$PRIMA pronti"
cp -r artwork-hd/. www/carte/hd/

passo "Scarica le immagini originali delle carte"
node scripts/scarica-carte.mjs originali

passo "Ingrandisce gli artwork mancanti (la prima volta è lungo)"
python3 -m venv /tmp/py && /tmp/py/bin/pip install --quiet numpy opencv-python-headless onnxruntime && /tmp/py/bin/python scripts/migliora-artwork.py www/carte 150 || echo "Ingrandimento non completato: per gli artwork mancanti si usano le immagini di riserva"
rm -f www/carte/hd/*.tmp.webp
cp -r www/carte/hd/. artwork-hd/
DOPO=$(ls artwork-hd | wc -l); echo "$DOPO artwork ingranditi in totale"
if [ "$DOPO" -gt "$PRIMA" ] || [ "$(gh release view artwork-hd --json tagName -q .tagName 2>/dev/null)" = artwork-hd ]; then echo "nuovi=si" >> "$GITHUB_OUTPUT"; fi
exit 0
fi

passo "Completa le immagini mancanti e attiva le copie dentro l'app"
node scripts/scarica-carte.mjs

passo "Crea il progetto Android"
npx cap add android
sed -i '0,/<activity/s//<activity android:screenOrientation="portrait"/' android/app/src/main/AndroidManifest.xml
F=$(find android/app/src/main/java -name MainActivity.java | head -1)
PKG=$(grep -m1 '^package ' "$F"); cp MainActivity.java "$F"; sed -i "1s/^package .*/$PKG/" "$F"
npx capacitor-assets generate --android --iconBackgroundColor "#f4f5f8" --splashBackgroundColor "#f4f5f8" || echo "Icona non generata: resta quella predefinita"
npx cap sync android

passo "Chiave di firma (gli aggiornamenti si installano sopra la versione precedente)"
mkdir -p ~/.android firma
K=~/.android/debug.keystore
if [ -f firma/firma.enc ]; then
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:FIRMA_PASSWORD -in firma/firma.enc -out "$K" || { echo "::error::La password in FIRMA_PASSWORD non è quella usata la prima volta"; exit 1; }
else
  if [ -f firma/debug.keystore ]; then cp firma/debug.keystore "$K"; git rm -q --cached firma/debug.keystore; rm -f firma/debug.keystore
  else rm -f "$K"; keytool -genkeypair -keystore "$K" -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"; fi
  openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:FIRMA_PASSWORD -in "$K" -out firma/firma.enc
  git config user.name "github-actions" && git config user.email "actions@github.com"
  git add firma/firma.enc && git commit -q -m "Chiave di firma cifrata [skip ci]"
  { git pull -q --rebase --autostash && git push -q; } || { echo "::error::Chiave di firma non salvata nel repository"; exit 1; }
fi

passo "Compila l'APK"
V=$(node -p "require('./package.json').version")
N=$((10#${GITHUB_RUN_NUMBER:-1}))
sed -i "s/versionCode .*/versionCode $N/; s/versionName .*/versionName \"$V\"/" android/app/build.gradle
(cd android && chmod +x gradlew && ./gradlew assembleDebug --no-daemon)
cp android/app/build/outputs/apk/debug/app-debug.apk "Nexus-HAT-v$V.apk"

passo "Mette l'APK nelle Releases"
gh release create "apk-$N" "Nexus-HAT-v$V.apk" --latest --title "Nexus HAT v$V (build $N)" --notes "Scarica Nexus-HAT-v$V.apk sul telefono e installalo."

passo "Toglie il vecchio archivio pubblico degli artwork, se c'è"
if gh release view artwork-hd >/dev/null 2>&1; then gh release delete artwork-hd --yes --cleanup-tag || true; fi
