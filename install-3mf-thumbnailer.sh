#!/usr/bin/env bash
# install-3mf-thumbnailer.sh
# Installe le thumbnailer 3MF pour Nautilus/Thunar/Nemo sous Ubuntu/Debian.
# Exécuter avec : sudo bash install-3mf-thumbnailer.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THUMBNAILER_PY="${SCRIPT_DIR}/3mf-thumbnailer.py"
THUMBNAILER_CONF="${SCRIPT_DIR}/3mf.thumbnailer"

# --- Vérifications préalables ---
if [[ $EUID -ne 0 ]]; then
    echo "Ce script doit être exécuté en tant que root (sudo)." >&2
    exit 1
fi

if ! command -v python3 &>/dev/null; then
    echo "python3 est requis mais introuvable." >&2
    exit 1
fi

if ! python3 -c "import PIL" &>/dev/null; then
    echo "Installation de Pillow..."
    apt-get install -y python3-pil || pip3 install Pillow
fi

# --- Enregistrement du type MIME 3MF ---
MIME_DIR="/usr/share/mime/packages"
cat > "${MIME_DIR}/model-3mf.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="model/3mf">
    <comment>3D Manufacturing Format</comment>
    <comment xml:lang="fr">Fichier 3D Manufacturing Format</comment>
    <glob pattern="*.3mf"/>
    <magic priority="50">
      <match type="string" offset="0" value="PK"/>
    </magic>
  </mime-type>
</mime-info>
EOF
update-mime-database /usr/share/mime

# --- Copie du script Python ---
install -m 755 "${THUMBNAILER_PY}" /usr/local/bin/3mf-thumbnailer

# --- Copie du fichier .thumbnailer ---
install -m 644 "${THUMBNAILER_CONF}" /usr/share/thumbnailers/3mf.thumbnailer

# --- Correctif Ubuntu 24.04 : AppArmor + user namespaces non privilégiés ---
# Ubuntu 24.04 active kernel.apparmor_restrict_unprivileged_userns=1 par défaut,
# ce qui empêche bwrap (sandbox de gnome-desktop) de créer l'interface loopback.
# La solution est identique à celle utilisée par Brave/Chrome sur Ubuntu 24.04 :
# un profil AppArmor flags=(unconfined) qui autorise userns pour Nautilus.
APPARMOR_PROFILE="/etc/apparmor.d/nautilus-thumbnailer-userns"
if [[ -d /etc/apparmor.d ]] && command -v apparmor_parser &>/dev/null; then
    cat > "${APPARMOR_PROFILE}" <<'APPARMOR'
# Allow Nautilus to create user namespaces so that gnome-desktop can run
# thumbnailer scripts inside a bubblewrap (bwrap) sandbox.
# Required on Ubuntu 24.04+ where apparmor_restrict_unprivileged_userns=1.

abi <abi/4.0>,
include <tunables/global>

profile nautilus /usr/bin/nautilus flags=(unconfined) {
  userns,

  # Site-specific additions and overrides. See local/README for details.
  include if exists <local/nautilus-thumbnailer-userns>
}
APPARMOR
    apparmor_parser -r "${APPARMOR_PROFILE}"
    echo "Profil AppArmor nautilus-thumbnailer-userns chargé."
else
    echo "AppArmor non disponible, correctif ignoré."
fi

# --- Nettoyage du cache des thumbnails pour forcer la régénération ---
if [[ -n "${SUDO_USER:-}" ]]; then
    USER_HOME="$(getent passwd "${SUDO_USER}" | cut -d: -f6)"
    THUMB_CACHE="${USER_HOME}/.cache/thumbnails"
    if [[ -d "${THUMB_CACHE}" ]]; then
        echo "Nettoyage du cache thumbnails de ${SUDO_USER}..."
        find "${THUMB_CACHE}" -name "*.png" -delete 2>/dev/null || true
    fi
fi

echo ""
echo "Installation terminée !"
echo "Redémarrez Nautilus avec : nautilus -q && nautilus &"
echo "(ou déconnectez/reconnectez-vous pour que les changements prennent effet)"
