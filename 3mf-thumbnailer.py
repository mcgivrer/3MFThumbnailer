#!/usr/bin/env python3
"""
Thumbnailer Ubuntu pour fichiers 3MF (BambuLab / Prusa / standard).
Usage : 3mf-thumbnailer.py <input.3mf> <output.png> <taille_max>

Les fichiers 3MF sont des archives ZIP.  Le script cherche une image
embarquée selon l'ordre de priorité suivant :
  1. Auxiliaries/.thumbnails/thumbnail_middle.png  (680×510)
  2. Metadata/plate_1.png                          (512×512, RGBA)
  3. Auxiliaries/.thumbnails/thumbnail_small.png   (~251×188)
  4. Auxiliaries/.thumbnails/thumbnail_3mf.png     (240×180)
  5. Premier fichier *.png trouvé dans l'archive
"""

import sys
import os
import zipfile
import io

# ---------------------------------------------------------------------------
# Ordre de priorité des chemins candidats
# ---------------------------------------------------------------------------
CANDIDATE_PATHS = [
    "Auxiliaries/.thumbnails/thumbnail_middle.png",
    "Metadata/plate_1.png",
    "Auxiliaries/.thumbnails/thumbnail_small.png",
    "Auxiliaries/.thumbnails/thumbnail_3mf.png",
]


def find_thumbnail_data(zf: zipfile.ZipFile) -> bytes | None:
    """Retourne les octets bruts du meilleur thumbnail disponible."""
    names = set(zf.namelist())

    # Ordre de priorité fixe
    for candidate in CANDIDATE_PATHS:
        if candidate in names:
            return zf.read(candidate)

    # Repli : premier PNG quelconque dans l'archive
    for name in zf.namelist():
        if name.lower().endswith(".png"):
            return zf.read(name)

    return None


def create_thumbnail(input_path: str, output_path: str, max_size: int) -> None:
    try:
        from PIL import Image
    except ImportError:
        sys.exit("Erreur : le module Pillow (PIL) est requis.\n"
                 "Installez-le avec : pip3 install Pillow")

    if not zipfile.is_zipfile(input_path):
        sys.exit(f"Erreur : '{input_path}' n'est pas un fichier ZIP/3MF valide.")

    with zipfile.ZipFile(input_path, "r") as zf:
        data = find_thumbnail_data(zf)

    if data is None:
        sys.exit(f"Erreur : aucune image PNG trouvée dans '{input_path}'.")

    img = Image.open(io.BytesIO(data))

    # Conversion en RGBA pour garantir la transparence, puis en RGB pour PNG
    if img.mode in ("RGBA", "LA") or (img.mode == "P" and "transparency" in img.info):
        background = Image.new("RGB", img.size, (255, 255, 255))
        if img.mode != "RGBA":
            img = img.convert("RGBA")
        background.paste(img, mask=img.split()[3])
        img = background
    else:
        img = img.convert("RGB")

    # Redimensionnement proportionnel
    img.thumbnail((max_size, max_size), Image.LANCZOS)

    # Création du répertoire de sortie si nécessaire
    out_dir = os.path.dirname(output_path)
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)

    img.save(output_path, "PNG")


def main() -> None:
    if len(sys.argv) != 4:
        print(f"Usage : {sys.argv[0]} <input.3mf> <output.png> <taille_max>",
              file=sys.stderr)
        sys.exit(1)

    input_path = sys.argv[1]
    output_path = sys.argv[2]

    try:
        max_size = int(sys.argv[3])
    except ValueError:
        sys.exit(f"Erreur : la taille '{sys.argv[3]}' doit être un entier.")

    if max_size <= 0:
        sys.exit("Erreur : la taille doit être un entier positif.")

    if not os.path.isfile(input_path):
        sys.exit(f"Erreur : fichier introuvable '{input_path}'.")

    create_thumbnail(input_path, output_path, max_size)


if __name__ == "__main__":
    main()
