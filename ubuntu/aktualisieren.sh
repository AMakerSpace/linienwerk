#!/usr/bin/env bash
# Holt die neueste Originalversion von Linienwerk, führt sie mit den Ubuntu-Anpassungen zusammen,
# prüft das Ergebnis und baut das .deb.
#   ./ubuntu/aktualisieren.sh                   aktualisieren, prüfen, bauen
#   ./ubuntu/aktualisieren.sh --veroeffentlichen  zusätzlich pushen und als Release bereitstellen
# Bei Konflikten oder fehlgeschlagener Prüfung bleibt der bisherige Stand unverändert.
set -euo pipefail
cd "$(dirname "$0")/.."
ORIGINAL="https://github.com/tommybeier/linienwerk.git"
FORK="${LINIENWERK_FORK:-AMakerSpace/linienwerk}"
publish=0; [ "${1:-}" = "--veroeffentlichen" ] && publish=1
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
stop() { printf '\nAbgebrochen: %s\n' "$*" >&2; exit 1; }

[ "$(git branch --show-current)" = ubuntu ] || stop "Bitte zuerst auf den Branch wechseln: git switch ubuntu"
[ -z "$(git status --porcelain --untracked-files=no)" ] || stop "Es gibt ungespeicherte Änderungen (git status)."
npm() { if type -P npm >/dev/null; then command npm "$@"; else COREPACK_ENABLE_DOWNLOAD_PROMPT=0 corepack npm@10 "$@"; fi; }
before="$(git rev-parse HEAD)"; tmp="$(mktemp -d)"; ok=0
finish() { rm -rf "$tmp"; if [ "$ok" = 0 ]; then git merge --abort 2>/dev/null || true; git reset -q --keep "$before"; fi; }
trap finish EXIT
# electron-builder ruft npm selbst auf
printf '#!/bin/sh\nexport COREPACK_ENABLE_DOWNLOAD_PROMPT=0\nexec corepack npm@10 "$@"\n' > "$tmp/npm"; chmod +x "$tmp/npm"
type -P npm >/dev/null || export PATH="$tmp:$PATH"

say "Original holen"
git fetch -q "$ORIGINAL" main; new="$(git rev-parse FETCH_HEAD)"
if git merge-base --is-ancestor "$new" HEAD; then echo "Keine neuen Änderungen im Original."
else
  git log --oneline --no-merges "HEAD..$new"
  if ! git merge -q --no-edit -m "Originalversion $(git show "$new:package.json" | grep -oPm1 '"version": "\K[^"]+') übernehmen" "$new"; then
    echo; echo "Diese Dateien wurden im Original und bei uns geändert:"; git diff --name-only --diff-filter=U
    stop "Die Änderungen passen nicht automatisch zusammen und müssen von Hand (oder mit Claude) zusammengeführt werden."
  fi
fi

say "Prüfen"
npm ci --no-audit --no-fund --loglevel=error
for f in src/*.js; do node --check "$f"; done
git show "$new:src/core.js" > "$tmp/core.js"
node ubuntu/pruefen.cjs "$tmp/core.js" || stop "Das Layout weicht vom Original ab."
node_modules/.bin/electron ubuntu/pruefen.cjs --user-data-dir="$tmp/profil" 2>/dev/null | grep . || stop "Das Programm startet nicht richtig."

say "Paket bauen"
version="$(node -p 'require("./package.json").version')"
last="$(git ls-remote --tags "https://github.com/$FORK.git" "v$version-linux.*" | grep -oP 'linux\.\K[0-9]+$' | sort -n | tail -n 1 || true)"
n=$(( ${last:-0} + 1 )); rm -rf dist
node -e 'const b = require("./package.json").build; b.deb = { ...b.deb, fpm: ["--iteration", process.argv[1]] }; require("fs").writeFileSync(process.argv[2], JSON.stringify(b))' "$n" "$tmp/bau.json"
node_modules/.bin/electron-builder --config "$tmp/bau.json" --linux deb --x64 --publish never | grep -E 'building|⨯' || true
deb="$(ls dist/*_amd64.deb 2>/dev/null)" || stop "Der Paketbau ist fehlgeschlagen."
ok=1; dpkg-deb -f "$deb" Package Version; echo "Installieren: sudo apt install $PWD/$deb"

if [ "$publish" = 1 ]; then
  say "Veröffentlichen"
  git push -q "https://github.com/$FORK.git" ubuntu
  gh release create "v$version-linux.$n" "$deb" -R "$FORK" --target "$(git rev-parse HEAD)" --latest \
    --title "Linienwerk $version für Ubuntu, Ausgabe $n (inoffiziell)" \
    --notes "Inoffizieller Ubuntu/Debian-Build von [Linienwerk](https://github.com/tommybeier/linienwerk) $version von Tom Beier.

\`\`\`bash
curl -fsSL https://raw.githubusercontent.com/$FORK/ubuntu/install.sh | LINIENWERK_REPO=$FORK bash
\`\`\`"
fi
say "Fertig."
