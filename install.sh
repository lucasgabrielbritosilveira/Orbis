#!/bin/bash
set -e

if [ "$EUID" -eq 0 ]; then
    echo "Do not run this script with sudo. Run it as a regular user."
    exit 1
fi

cd "$(dirname "$0")"

install_pipewire() {
    DEST="$HOME/.config/pipewire/pipewire.conf.d"
    mkdir -p "$DEST"

    if ! cmp -s pipewire/orbis-equalizer.conf "$DEST/orbis-equalizer.conf"; then
        install -Dm644 pipewire/orbis-equalizer.conf "$DEST/orbis-equalizer.conf"
        echo "Restarting PipeWire (audio will drop for 1-2 seconds)..."
        systemctl --user restart pipewire pipewire-pulse wireplumber
        sleep 2
    fi

    if pw-cli ls Node | grep -q 'effect_input.orbis_equalizer'; then
        echo "Sink 'Orbis Equalizer' is active."
    else
        echo "Sink did not appear. Check: journalctl --user -u pipewire -n 50"
    fi
}

package_plasmoid() {
    OUT="$PWD/OrbisEqualizer.plasmoid"
    rm -f "$OUT"
    (cd plasmoid && zip -qr "$OUT" .)
    echo "Created package: $OUT"
}

MODE="install"

case "${1:-}" in
    ""|"--install"|"-i"|"install")
        MODE="install"
        ;;
    "--run"|"-r"|"run")
        MODE="run"
        ;;
    "--pipewire"|"-p"|"pipewire")
        MODE="pipewire"
        ;;
    "--package"|"package")
        MODE="package"
        ;;
    "--uninstall"|"uninstall")
        MODE="uninstall"
        ;;
    "--help"|"-h")
        echo "Usage: ./install.sh [--run | --pipewire | --package | --uninstall]"
        echo "  (default)    Install PipeWire sink and Orbis Equalizer widget"
        echo "  --run        Preview the widget in plasmoidviewer"
        echo "  --pipewire   Install only the PipeWire sink configuration"
        echo "  --package    Build a distributable OrbisEqualizer.plasmoid archive"
        echo "  --uninstall  Remove the Orbis Equalizer widget from Plasma"
        exit 0
        ;;
    *)
        echo "Unknown option: $1"
        echo "Usage: ./install.sh [--run | --pipewire | --package | --uninstall]"
        exit 1
        ;;
esac

if [ "$MODE" = "pipewire" ]; then
    install_pipewire
    exit 0
fi

if [ "$MODE" = "package" ]; then
    package_plasmoid
    exit 0
fi

if [ "$MODE" = "uninstall" ]; then
    kpackagetool6 --type Plasma/Applet --remove org.kde.orbisequalizer 2>/dev/null || true
    systemctl --user restart plasma-plasmashell.service
    echo "Orbis Equalizer widget removed."
    exit 0
fi

if [ "$MODE" = "run" ]; then
    echo "Ensuring PipeWire sink is configured..."
    install_pipewire
    echo "Launching PlasmoidViewer..."
    exec plasmoidviewer -a ./plasmoid
fi

echo "Installing PipeWire sink..."
install_pipewire

echo "Installing Orbis Equalizer plasmoid..."
kpackagetool6 --type Plasma/Applet --upgrade plasmoid 2>/dev/null || \
kpackagetool6 --type Plasma/Applet --install plasmoid

echo "Restarting Plasma Shell..."
systemctl --user restart plasma-plasmashell.service

echo "Installation complete. Orbis Equalizer is ready to use."
