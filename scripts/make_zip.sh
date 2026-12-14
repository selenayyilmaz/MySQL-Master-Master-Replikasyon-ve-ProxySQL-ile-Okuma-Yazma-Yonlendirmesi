#!/usr/bin/env bash
# Teslim paketi grp2_codes.zip (en fazla 20 MB). Yalnızca commit'lenmiş dosyalar girer;
# .env git'te olmadığı için pakete giremez, .env.example girer.
# Kullanım: bash scripts/make_zip.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ZIP=grp2_codes.zip

[[ -z "$(git status --porcelain)" ]] || echo "UYARI: commit'lenmemiş değişiklikler pakete girmeyecek:" && git status --short
git archive --format=zip --prefix=grp2_codes/ -o "$ZIP" HEAD
list=$(git ls-tree -r --name-only HEAD)
if grep -qE '(^|/)\.env$' <<<"$list"; then rm "$ZIP"; echo "HATA: .env commit'lenmiş, paket silindi" >&2; exit 1; fi
grep -qx '.env.example' <<<"$list" || { rm "$ZIP"; echo "HATA: .env.example eksik" >&2; exit 1; }
size=$(wc -c < "$ZIP")
(( size <= 20000000 )) || { echo "HATA: paket 20 MB sınırını aşıyor ($size bayt)" >&2; exit 1; }
echo "$ZIP hazır: $(wc -l <<<"$list") dosya, $((size / 1000)) KB"
