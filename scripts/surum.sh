#!/usr/bin/env bash
# Uygulama sürümünün tek kaynağı: depo kökündeki VERSION dosyası (ör. 0.1.0).
# paketle.sh ve Mac CI bunu okur. Biçim MAJOR.MINOR.PATCH değilse hata verir.
# Kullanım: scripts/surum.sh [VERSION dosyası]
set -euo pipefail
DOSYA="${1:-$(cd "$(dirname "$0")/.." && pwd)/VERSION}"
[ -f "$DOSYA" ] || { echo "VERSION dosyası yok: $DOSYA" >&2; exit 1; }
SURUM="$(tr -d ' \t\r\n' < "$DOSYA")"
[[ "$SURUM" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Geçersiz sürüm: '$SURUM' (MAJOR.MINOR.PATCH olmalı)" >&2; exit 1; }
printf '%s\n' "$SURUM"
