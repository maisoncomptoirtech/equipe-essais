#!/usr/bin/env python3
"""Outils sans dépendance pour la chaîne d'édition MCT (essai).

  fiche.py lire <livre.yml> <cle>              → affiche une valeur de la fiche du livre
  fiche.py couverture <livre.yml> <sortie.svg> → couverture TYPOGRAPHIQUE (aucune IA, aucun service d'image)
  fiche.py empreinte <dossier manuscrit>       → empreinte SHA-256 du manuscrit (noms + contenus, triés)

L'empreinte sert à prouver qu'une retouche de couverture n'a pas changé le manuscrit validé.
"""
import hashlib
import html
import pathlib
import sys
import textwrap


def lire_fiche(chemin):
    fiche = {}
    for ligne in pathlib.Path(chemin).read_text(encoding="utf-8").splitlines():
        ligne = ligne.strip()
        if not ligne or ligne.startswith("#") or ":" not in ligne:
            continue
        cle, valeur = ligne.split(":", 1)
        fiche[cle.strip()] = valeur.strip().strip('"')
    return fiche


def empreinte(dossier):
    h = hashlib.sha256()
    for f in sorted(pathlib.Path(dossier).glob("*.md")):
        h.update(f.name.encode() + b"\0" + f.read_bytes() + b"\0")
    return h.hexdigest()


def couverture(fiche):
    larg, haut = 1600, 2560
    fond = fiche.get("couleur_fond", "#111111")
    or_ = fiche.get("couleur_titre", "#C9A227")
    texte = fiche.get("couleur_texte", "#F5F1E6")
    lignes = textwrap.wrap(fiche.get("titre", "Sans titre"), 16) or ["Sans titre"]
    taille = 150 if max(map(len, lignes)) <= 12 else 124
    y0 = 980 - (len(lignes) - 1) * taille * 0.6
    titre = "".join(
        f'<text x="800" y="{y0 + i * taille * 1.15:.0f}" font-size="{taille}" font-weight="700" '
        f'fill="{or_}" text-anchor="middle" font-family="DejaVu Serif, Georgia, serif">{html.escape(l)}</text>'
        for i, l in enumerate(lignes)
    )
    bas_titre = y0 + (len(lignes) - 1) * taille * 1.15
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{larg}" height="{haut}" viewBox="0 0 {larg} {haut}">
<rect width="100%" height="100%" fill="{fond}"/>
<rect x="90" y="90" width="{larg - 180}" height="{haut - 180}" fill="none" stroke="{or_}" stroke-width="6"/>
<rect x="120" y="120" width="{larg - 240}" height="{haut - 240}" fill="none" stroke="{or_}" stroke-width="2"/>
{titre}
<line x1="600" x2="1000" y1="{bas_titre + 110:.0f}" y2="{bas_titre + 110:.0f}" stroke="{or_}" stroke-width="4"/>
<text x="800" y="{bas_titre + 230:.0f}" font-size="64" fill="{texte}" text-anchor="middle" font-style="italic" font-family="DejaVu Serif, Georgia, serif">{html.escape(fiche.get("sous_titre", ""))}</text>
<text x="800" y="{haut - 260}" font-size="56" fill="{texte}" text-anchor="middle" letter-spacing="6" font-family="DejaVu Sans, Arial, sans-serif">{html.escape(fiche.get("auteur", "").upper())}</text>
</svg>
"""


if __name__ == "__main__":
    action = sys.argv[1] if len(sys.argv) > 1 else ""
    if action == "lire":
        print(lire_fiche(sys.argv[2]).get(sys.argv[3], ""))
    elif action == "couverture":
        pathlib.Path(sys.argv[3]).write_text(couverture(lire_fiche(sys.argv[2])), encoding="utf-8")
    elif action == "empreinte":
        print(empreinte(sys.argv[2]))
    else:
        sys.exit(__doc__)
