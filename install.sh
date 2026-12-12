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
    "--help"|"-h")
        echo "Usage: ./install.sh [--run | --pipewire]"
        echo "  (default)   Build and install Orbis Equalizer for the current user"
        echo "  --run       Build and preview the widget in plasmoidviewer"
        echo "  --pipewire  Install only the PipeWire sink configuration"
        exit 0
        ;;
    *)
        echo "Unknown option: $1"
        echo "Usage: ./install.sh [--run | --pipewire]"
        exit 1
        ;;
esac

if [ "$MODE" = "pipewire" ]; then
    install_pipewire
    exit 0
fi

echo "Configuring build directory..."
cmake -B build -S . \
    -DCMAKE_INSTALL_PREFIX="$HOME/.local" \
    -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF

echo "Building project..."
cmake --build build --target all

if [ "$MODE" = "run" ]; then
    echo "Ensuring PipeWire sink is configured..."
    install_pipewire

    export QML_IMPORT_PATH="$PWD/build/qml:$HOME/.local/lib/qt6/qml"
    export QML2_IMPORT_PATH="$QML_IMPORT_PATH"
    export LD_LIBRARY_PATH="$PWD/build/bin:$LD_LIBRARY_PATH"

    echo "Launching PlasmoidViewer..."
    exec plasmoidviewer -a ./plasmoid
fi

echo "Installing binaries and plugins into ~/.local..."
cmake --install build

echo "Syncing QML plugin with Plasma 6 import paths..."
SRC_DIR="$HOME/.local/lib/x86_64-linux-gnu/qml/org/kde/orbisequalizer"
DEST_DIR="$HOME/.local/lib/qt6/qml/org/kde/orbisequalizer"
DEST_FALLBACK="$HOME/.local/lib/qml/org/kde/orbisequalizer"

if [ -d "$SRC_DIR" ]; then
    mkdir -p "$DEST_DIR"
    mkdir -p "$DEST_FALLBACK"
    cp -r "$SRC_DIR"/* "$DEST_DIR/"
    cp -r "$SRC_DIR"/* "$DEST_FALLBACK/"
    echo "QML module copied to Qt6 and QML directories."
else
    mkdir -p "$DEST_DIR"
    find build -name "liborbisequalizer_backendplugin.so" -exec cp {} "$DEST_DIR/" \;
    find build -name "liborbisequalizer_backend.so" -exec cp {} "$DEST_DIR/" \;
    find build -name "orbisequalizer_backend.qmltypes" -exec cp {} "$DEST_DIR/" \;
    find build -name "qmldir" -exec cp {} "$DEST_DIR/" \;
    echo "QML module located in build directory and synced."
fi

echo "Installing PipeWire sink..."
install_pipewire

echo "Updating KDE plasmoid package metadata..."
kpackagetool6 --type Plasma/Applet --upgrade plasmoid 2>/dev/null || \
kpackagetool6 --type Plasma/Applet --install plasmoid

echo "Restarting Plasma Shell..."
systemctl --user restart plasma-plasmashell.service

echo "Installation complete. Orbis Equalizer is ready to use."
