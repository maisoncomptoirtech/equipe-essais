#!/usr/bin/env bash
# Chaîne d'export de l'essai Édition MCT : couverture → EPUB contrôlé (EPUBCheck) → PDF lisible.
# Aucun appel IA, aucun service payant : pandoc, EPUBCheck (Java), Chromium/Chrome sans écran, rsvg-convert.
# Usage : outils/construire.sh <dossier livre> <dossier sortie>
#   Variables : EPUBCHECK_JAR (chemin du .jar d'EPUBCheck), NAVIGATEUR (chrome ou chromium)
set -euo pipefail
LIVRE=$(cd "${1:?dossier du livre}" && pwd)
SORTIE=$(mkdir -p "${2:?dossier de sortie}" && cd "$2" && pwd)
OUTILS=$(cd "$(dirname "$0")" && pwd)
FICHE="$LIVRE/livre.yml"
MANUSCRIT="$LIVRE/manuscrit"
lire() { python3 "$OUTILS/fiche.py" lire "$FICHE" "$1"; }

shopt -s nullglob
CHAPITRES=("$MANUSCRIT"/*.md)
[ ${#CHAPITRES[@]} -gt 0 ] || { echo "✘ Aucun chapitre dans $MANUSCRIT"; exit 1; }

# 1. Couverture : image fournie (livre/couverture/image.jpg, .jpeg ou .png) sinon couverture typographique.
COUV=""
for f in "$LIVRE"/couverture/image.jpg "$LIVRE"/couverture/image.jpeg "$LIVRE"/couverture/image.png; do [ -f "$f" ] && { COUV="$f"; break; }; done
if [ -n "$COUV" ]; then
  TYPE_COUV="image fournie ($(basename "$COUV"))"
else
  python3 "$OUTILS/fiche.py" couverture "$FICHE" "$SORTIE/couverture.svg"
  rsvg-convert -w 1600 -h 2560 "$SORTIE/couverture.svg" -o "$SORTIE/couverture.png"
  COUV="$SORTIE/couverture.png"; TYPE_COUV="typographique (générée sans IA)"
fi

META=(--metadata "title=$(lire titre)" --metadata "subtitle=$(lire sous_titre)" --metadata "author=$(lire auteur)"
      --metadata "lang=$(lire langue)" --metadata "identifier=$(lire identifiant)" --metadata "toc-title=Sommaire")

# 2. EPUB 3 puis contrôle EPUBCheck (le livre est refusé s'il y a la moindre erreur).
pandoc "${CHAPITRES[@]}" -o "$SORTIE/livre.epub" --to epub3 --split-level=1 --toc --toc-depth=1 \
  --epub-cover-image="$COUV" --css "$OUTILS/style-epub.css" "${META[@]}"
java -jar "${EPUBCHECK_JAR:?chemin du fichier EPUBCheck}" "$SORTIE/livre.epub" > "$SORTIE/epubcheck.txt" 2>&1 \
  || { cat "$SORTIE/epubcheck.txt"; echo "✘ EPUBCheck a trouvé des erreurs"; exit 1; }

# 3. PDF lisible (A5) : page HTML imprimée par le navigateur sans écran.
cp "$COUV" "$SORTIE/couverture-pdf.${COUV##*.}"
pandoc "${CHAPITRES[@]}" -s -o "$SORTIE/livre.html" --css "$OUTILS/style-pdf.css" --embed-resources \
  --include-before-body=<(printf '<section class="couverture"><img src="%s" alt=""></section>' "$SORTIE/couverture-pdf.${COUV##*.}") \
  --toc --toc-depth=1 "${META[@]}"
"${NAVIGATEUR:-chromium}" --headless --no-sandbox --disable-gpu --no-pdf-header-footer \
  --print-to-pdf="$SORTIE/livre.pdf" "file://$SORTIE/livre.html" >/dev/null 2>&1
PAGES=$(pdfinfo "$SORTIE/livre.pdf" | awk '/^Pages:/ {print $2}')
pdftotext "$SORTIE/livre.pdf" - | grep -q "$(head -1 "${CHAPITRES[0]}" | sed 's/^# //')" \
  || { echo "✘ Le PDF ne contient pas le texte attendu"; exit 1; }

# 4. Résumé (sert aussi de commentaire dans la pull request).
EMPREINTE=$(python3 "$OUTILS/fiche.py" empreinte "$MANUSCRIT")
if grep -q 'No errors or warnings detected' "$SORTIE/epubcheck.txt"; then ETAT_EPUB='0 erreur, 0 avertissement'
else ETAT_EPUB=$(grep -E 'Messages:' "$SORTIE/epubcheck.txt" || echo 'voir epubcheck.txt'); fi
{
  printf '%s\n\n' '**Export du livre** — outil : GitHub Actions (pandoc, EPUBCheck, Chromium), aucune IA'
  printf -- '- Chapitres : %s\n' "${#CHAPITRES[@]}"
  printf -- '- Couverture : %s\n' "$TYPE_COUV"
  printf -- '- EPUB : contrôlé par EPUBCheck, %s\n' "$ETAT_EPUB"
  printf -- '- PDF : %s pages, texte lisible (A5)\n' "$PAGES"
  printf -- '- Empreinte du manuscrit : `%s`\n' "$EMPREINTE"
} > "$SORTIE/resume.md"
cat "$SORTIE/resume.md"
rm -f "$SORTIE/livre.html" "$SORTIE/couverture-pdf."*
