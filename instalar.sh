#!/bin/bash
# Instalador universal e permanente do Mosaico Zap (sempre puxa a última versão).
# Uso:
#   Oficial: curl -fsSL https://raw.githubusercontent.com/rodrigosarda-stack/mosaico-zap-releases/main/instalar.sh | bash
#   Staging: curl -fsSL https://raw.githubusercontent.com/rodrigosarda-stack/mosaico-zap-releases/main/instalar.sh | bash -s staging
set -euo pipefail

CANAL="${1:-prod}"
BASE="https://raw.githubusercontent.com/rodrigosarda-stack/mosaico-zap-releases/main"

if [ "$CANAL" = "staging" ]; then
    FEED="$BASE/latest-staging.json"
    APP_NAME="Mosaico Zap Staging.app"
else
    FEED="$BASE/latest.json"
    APP_NAME="Mosaico Zap.app"
fi

echo "==> Consultando última versão ($CANAL)..."
JSON="$(curl -fsSL "$FEED?t=$(date +%s)")"
read -r VERSAO URL SHA <<< "$(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
print(d["version"], d["url"], d["sha256"])
' <<< "$JSON")"

[ -z "$VERSAO" ] || [ -z "$URL" ] && { echo "Erro: manifesto vazio."; exit 1; }
echo "==> Baixando $APP_NAME v$VERSAO..."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
ZIP="$TMP/app.zip"
curl -fL --progress-bar "$URL" -o "$ZIP"

SHA_REAL="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
if [ "$SHA_REAL" != "$SHA" ]; then
    echo "Erro: arquivo corrompido (SHA-256 não confere)."
    exit 1
fi

ditto -xk "$ZIP" "$TMP/out"
SRC_APP="$TMP/out/$APP_NAME"
[ ! -d "$SRC_APP" ] && SRC_APP="$(find "$TMP/out" -maxdepth 2 -name "*.app" | head -n 1)"
[ -z "$SRC_APP" ] || [ ! -d "$SRC_APP" ] && { echo "Erro: aplicativo não encontrado no pacote."; exit 1; }

xattr -cr "$SRC_APP" 2>/dev/null || true

DEST_DIR="/Applications"
if [ ! -w "$DEST_DIR" ]; then
    DEST_DIR="$HOME/Applications"
    mkdir -p "$DEST_DIR"
fi

# Fecha cópia antiga se estiver aberta antes de substituir
PROC_NAME="${APP_NAME%.app}"
osascript -e "tell application \"$PROC_NAME\" to quit" >/dev/null 2>&1 || true
sleep 1
pkill -f "/$APP_NAME/Contents/MacOS/MosaicoZap" >/dev/null 2>&1 || true
sleep 0.5

rm -rf "$DEST_DIR/$APP_NAME"
cp -R "$SRC_APP" "$DEST_DIR/$APP_NAME"
xattr -cr "$DEST_DIR/$APP_NAME" 2>/dev/null || true

# Atualiza cópia extra em ~/Applications caso o Mac já tivesse outra lá
EXTRA_USER="$HOME/Applications/$APP_NAME"
if [ "$DEST_DIR" = "/Applications" ] && [ -d "$EXTRA_USER" ]; then
    rm -rf "$EXTRA_USER"
    cp -R "$SRC_APP" "$EXTRA_USER"
    xattr -cr "$EXTRA_USER" 2>/dev/null || true
fi

echo "==> Pronto! Abrindo $APP_NAME v$VERSAO..."
open "$DEST_DIR/$APP_NAME"
