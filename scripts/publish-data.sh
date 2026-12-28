#!/usr/bin/env bash
# Descarga los datos de Indexa desde este equipo y los sube a main.
# El push dispara el workflow, que compila y publica la web.
#
# Se ejecuta en local porque Indexa responde HTTP 403 a los servidores de
# GitHub Actions desde el 24-12-2026.
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")/.."

avisar() { command -v notify-send >/dev/null && notify-send -u critical "Indexa tracker" "$1" || true; }

fallo() {
  # No dejar a medias una descarga parcial: unos CSV nuevos y otros viejos.
  git checkout -q -- public/data 2>/dev/null || true
  echo "ERROR: $1" >&2
  avisar "$1"
  exit 1
}

if [ "$(git branch --show-current)" != "main" ] || [ -n "$(git status --porcelain)" ]; then
  echo "ERROR: esta copia debe estar en main y sin cambios pendientes" >&2
  avisar "La copia local tiene cambios pendientes; no se actualizan los datos."
  exit 1
fi

# Al arrancar el equipo la red puede tardar: hasta ~2 minutos de margen.
sincronizado=0
for _ in 1 2 3 4 5 6 7 8; do
  if git pull -q --rebase origin main; then sincronizado=1; break; fi
  git rebase --abort 2>/dev/null || true
  sleep "${ESPERA_RED:-15}"
done
[ "$sincronizado" = 1 ] || fallo "No se pudo sincronizar con GitHub."

npm run --silent update-data || fallo "Falló la descarga de datos de Indexa."

git add public/data
if ! git diff --staged --quiet; then
  git commit -q -m "data: update Indexa data ($(date +%F))"
fi

# También sube commits que quedaran pendientes de una ejecución anterior.
if [ -n "$(git log --oneline origin/main..HEAD)" ]; then
  git push -q origin main || fallo "No se pudieron subir los datos; se reintentará en la próxima ejecución."
  echo "Datos publicados: $(git log -1 --format='%h %s')"
else
  echo "Sin cambios en los datos"
fi
