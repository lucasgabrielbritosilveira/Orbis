# Orbis Equalizer

A **system-wide** 10-band audio equalizer for **KDE Plasma 6**. All system audio goes through a PipeWire virtual sink, and the widget controls the band gains in real time.

![Orbis Equalizer](docs/screenshot.png)

## Features

- 10-band equalizer (60 Hz to 16 kHz), from -12 to +12 dB in 0.5 dB steps
- 10 presets: Flat, Rock, Pop, Bass, Vocal, Podcast, Electronic, Jazz, Classical and Loudness
- One-click on/off (bypass)
- Automatic headroom: lowers the volume by the amount of the largest EQ boost to prevent clipping
- Compact interface that follows your Plasma theme
- Works on the desktop or in a panel (in a panel it becomes an icon that opens a popup)

## How it works

```
Apps ──► Orbis Equalizer (virtual sink) ──► your real output (HDMI, headphones, etc.)
                    ▲
                    │  band gains
           Orbis widget (QML + C++)
```

1. A PipeWire `filter-chain` module creates the virtual sink **Orbis Equalizer**. It contains a preamp (`preamp`) and 10 biquad filters (`eq_band_0` to `eq_band_9`).
2. The C++ backend watches PipeWire to find the filter nodes and sends the gains with `pw-cli set-param`.
3. The QML widget shows the sliders and talks to the backend.

Only audio sent to the Orbis sink goes through the equalizer.

## Requirements

**To use**
- KDE Plasma 6
- PipeWire with WirePlumber and `pipewire-pulse`
- `pw-cli` (usually in the `pipewire-bin` or `pipewire-utils` package)

**To build**
- CMake 3.22 or newer and a C++20 compiler
- Qt 6.6 or newer (Core, Qml)
- Extra CMake Modules (ECM)
- Development headers for `libpipewire-0.3`

Package names vary between distributions. On Debian-based distributions, look for packages like `libpipewire-0.3-dev`, `extra-cmake-modules` and `qt6-declarative-dev`.

## Installation

```bash
git clone https://github.com/lucasgabrielbritosilveira/Orbis
cd Orbis
./install.sh
```

Do not run `install.sh` with `sudo`. It:

1. Builds the project and installs it into `~/.local`
2. Installs the PipeWire configuration into `~/.config/pipewire/pipewire.conf.d/` and restarts PipeWire (audio drops for 1 or 2 seconds)
3. Registers the plasmoid and restarts `plasmashell`

Then right-click the panel or desktop, choose **Add Widgets** and search for **Orbis Equalizer**.

### If Plasma can't find the QML module

If the widget opens with an error saying the module `org.kde.orbisequalizer` was not found, create the file below and log out and back in:

```bash
mkdir -p ~/.config/plasma-workspace/env
cat > ~/.config/plasma-workspace/env/orbis.sh <<'EOT'
export QML_IMPORT_PATH="$HOME/.local/lib/qt6/qml:$HOME/.local/lib/x86_64-linux-gnu/qml:$QML_IMPORT_PATH"
export QML2_IMPORT_PATH="$QML_IMPORT_PATH"
EOT
```

## PipeWire configuration

The file is `pipewire/orbis-equalizer.conf` in the project, and it is installed at `~/.config/pipewire/pipewire.conf.d/orbis-equalizer.conf`.

**Set your real output.** Find the name of your sink and add a `target.object` line in the `playback.props` block:

```bash
pactl list short sinks
```

```
target.object = "alsa_output.pci-0000_03_00.1.hdmi-stereo"
```

Restart only PipeWire (not WirePlumber) to apply it:

```bash
systemctl --user restart pipewire pipewire-pulse
```

> `./install.sh` overwrites the installed file when it differs from the project's file. If you edited the installed one, copy your edited version to `pipewire/orbis-equalizer.conf` before running `./install.sh` again. You can also apply only the PipeWire configuration with `./install.sh --pipewire`.

## Usage

1. Open the sound settings (or the volume applet) and select **Orbis Equalizer** as the default output.
2. If it doesn't show up in the system tray applet, enable the option to show virtual devices using the list icon at the top of the applet.
3. Play something and move the sliders.

You can also set the default from the terminal:

```bash
wpctl status                  # note the number of "Orbis Equalizer" under Sinks
wpctl set-default <NUMBER>
```

### Widget controls

| Control | What it does |
|---|---|
| Preset list | Applies a preset. Moving a slider switches it to "Custom" |
| Power button | Turns the equalizer on or off (bypass) |
| Menu ☰ | Reset to flat, reapply the current preset, and toggle automatic headroom |

### Presets

Gains in dB, for the bands at 60, 170, 310, 600, 1k, 3k, 6k, 12k, 14k and 16k Hz.

| Preset | 60 | 170 | 310 | 600 | 1k | 3k | 6k | 12k | 14k | 16k |
|---|---|---|---|---|---|---|---|---|---|---|
| Flat | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Rock | 4 | 3 | -1 | -2 | 1 | 3 | 5 | 6 | 6 | 5 |
| Pop | -1 | 2 | 4 | 3 | 0 | -2 | -1 | 2 | 3 | 3 |
| Bass | 7 | 6 | 4 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| Vocal | -3 | -2 | 0 | 2 | 4 | 4 | 3 | 1 | 0 | -1 |
| Podcast | -6 | -4 | -1 | 2 | 4 | 4 | 2 | 0 | -2 | -3 |
| Electronic | 5 | 4 | 1 | 0 | -2 | 2 | 1 | 1 | 4 | 5 |
| Jazz | 3 | 2 | 1 | 2 | -2 | -2 | 0 | 1 | 2 | 3 |
| Classical | 0 | 0 | 0 | 0 | 0 | 0 | -2 | -3 | -3 | -4 |
| Loudness | 6 | 4 | 1 | 0 | -1 | -1 | 0 | 2 | 4 | 5 |

To add a new preset, add a line `m_presets["Name"] = {...}` in the constructor in `backend/src/backend_manager.cpp` and include the name in the `order` list in `availablePresets()`.

## Development

To test without installing into Plasma:

```bash
./install.sh --run
```

The script builds, makes sure the PipeWire sink exists, and opens `plasmoidviewer` using the module straight from the `build/` folder.

### Layout

```
Orbis/
├── backend/              C++ backend (PipeWire connection, presets, gains)
│   ├── include/
│   └── src/
├── plasmoid/             Plasma widget
│   ├── metadata.json
│   └── contents/ui/main.qml
├── pipewire/
│   └── orbis-equalizer.conf   Virtual sink (filter-chain)
├── install.sh            Builds and installs everything (supports --run and --pipewire)
└── CMakeLists.txt
```

## Troubleshooting

**Orbis doesn't show up in the outputs.** Check that the sink exists with `pw-cli ls Node | grep orbis`. If it doesn't, check the log: `journalctl --user -u pipewire -b --no-pager | tail -40`. If it exists but only shows up in the sound settings, enable the option to show virtual devices in the tray applet.

**I selected Orbis and the sound stopped.** The sink isn't connected to a real output. Set `target.object` (see "PipeWire configuration").

**I move the sliders and nothing changes.**
- Close and reopen the plasmoid after any PipeWire restart, so it picks up the new node IDs.
- Check that the nodes `effect_input.orbis_equalizer` and `effect_output.orbis_equalizer` exist.
- Test by hand: `pw-cli set-param <ID> Props '{ params = [ "eq_band_0:Gain" 12.0 ] }'`

**The error "unknown resource" shows up in the console.** The backend sent a command to a node ID that no longer exists. Reopen the plasmoid.

**The sink shows up twice.** There are probably two `.conf` files loading the module. Find them with `grep -rl orbis ~/.config/pipewire /etc/pipewire` and keep only one.

**Audio outputs disappeared after a restart.** Restart only `pipewire` and `pipewire-pulse`. Restarting `wireplumber` can drop devices on some systems.

## Limitations

- Each slider adjustment spawns a `pw-cli` process. It works well for normal use, but it could be replaced with sending directly through the PipeWire API.
- The equalizer is global, with no per-application adjustment.
- There is no compressor or volume normalization.
- When the widget opens, the gains start at the Rock preset instead of being read from the current PipeWire state.

## License

Distributed under the **GNU General Public License v3.0**. See the [LICENSE](LICENSE) file.
