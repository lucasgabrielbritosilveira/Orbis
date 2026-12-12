# Orbis Equalizer

A **system-wide** 10-band audio equalizer for **KDE Plasma 6** — pure QML, no compilation required. All system audio goes through a PipeWire virtual sink, and the widget controls the band gains in real time.

![Orbis Equalizer](docs/screenshot.png)

## Features

- 10-band equalizer (60 Hz to 16 kHz), from -12 to +12 dB in 0.5 dB steps
- 10 presets: Flat, Rock, Pop, Bass, Vocal, Podcast, Electronic, Jazz, Classical and Loudness
- One-click on/off (bypass)
- Automatic headroom: lowers the volume by the amount of the largest EQ boost to prevent clipping
- Saves your active state, preset, band gains and headroom preference across restarts
- Compact interface that follows your Plasma theme
- Works on the desktop or in a panel (in a panel it becomes an icon that opens a popup)
- Pure QML `.plasmoid` — no build tools or compiler needed

## How it works

```
Apps ──► Orbis Equalizer (virtual sink) ──► your real output (HDMI, headphones, etc.)
                    ▲
                    │  band gains (pw-cli)
           Orbis widget (QML)
```

1. A PipeWire `filter-chain` module creates the virtual sink **Orbis Equalizer**. It contains a preamp (`preamp`) and 10 biquad filters (`eq_band_0` to `eq_band_9`).
2. The QML widget discovers the filter nodes and applies band gains in real time using `pw-cli`.

Only audio sent to the Orbis sink goes through the equalizer.

## Requirements

- KDE Plasma 6 (with `plasma5support`, included by default)
- PipeWire with WirePlumber and `pipewire-pulse`
- `pw-cli` (usually in the `pipewire-bin` or `pipewire-utils` package)

## Installation

### Quick install (recommended)

```bash
git clone https://github.com/lucasgabrielbritosilveira/Orbis
cd Orbis
./install.sh
```

Do not run `install.sh` with `sudo`. It:

1. Installs the PipeWire configuration into `~/.config/pipewire/pipewire.conf.d/` and restarts PipeWire (audio drops for 1 or 2 seconds)
2. Registers the plasmoid with `kpackagetool6` and restarts `plasmashell`

Then right-click the panel or desktop, choose **Add Widgets** and search for **Orbis Equalizer**.

### Installing from a `.plasmoid` package

To build a distributable `.plasmoid` file (for local GUI installation or uploading to the KDE Store):

```bash
./install.sh --package
```

This creates `OrbisEqualizer.plasmoid`, which can be installed via **Add Widgets → Get New... → Install from local file...** (or `kpackagetool6 --type Plasma/Applet --install OrbisEqualizer.plasmoid`). You still need to install the PipeWire sink configuration once with `./install.sh --pipewire`.

### Uninstall

```bash
./install.sh --uninstall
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

To add a new preset, add it to `presets` and `presetOrder` in `plasmoid/contents/ui/PipeWireBackend.qml`.

## Development

To preview without installing into Plasma:

```bash
./install.sh --run
```

The script makes sure the PipeWire sink exists and opens `plasmoidviewer` directly from `plasmoid/`.

### Layout

```
Orbis/
├── plasmoid/                         Plasma widget (pure QML)
│   ├── metadata.json
│   └── contents/
│       ├── config/main.xml           Persistent widget settings
│       └── ui/
│           ├── main.qml              Equalizer UI
│           └── PipeWireBackend.qml   PipeWire control and presets
├── pipewire/
│   └── orbis-equalizer.conf          Virtual sink (filter-chain)
└── install.sh                        Install, preview (--run), package (--package), uninstall
```

## Troubleshooting

**Orbis doesn't show up in the outputs.** Check that the sink exists with `pw-cli ls Node | grep orbis`. If it doesn't, check the log: `journalctl --user -u pipewire -b --no-pager | tail -40`. If it exists but only shows up in the sound settings, enable the option to show virtual devices in the tray applet.

**I selected Orbis and the sound stopped.** The sink isn't connected to a real output. Set `target.object` (see "PipeWire configuration").

**The header shows "No sink" or sliders do nothing.**
- Check that the nodes `effect_input.orbis_equalizer` and `effect_output.orbis_equalizer` exist (`pw-cli ls Node | grep orbis`).
- Reopen the widget popup after a PipeWire restart to trigger node discovery immediately.
- Test by hand: `pw-cli set-param <ID> Props '{ params = [ "eq_band_0:Gain" 12.0 ] }'`

**The sink shows up twice.** There are probably two `.conf` files loading the module. Find them with `grep -rl orbis ~/.config/pipewire /etc/pipewire` and keep only one.

**Audio outputs disappeared after a restart.** Restart only `pipewire` and `pipewire-pulse`. Restarting `wireplumber` can drop devices on some systems.

## Limitations
- There is no compressor or volume normalization.

## License

Distributed under the **GNU General Public License v3.0**. See the [LICENSE](LICENSE) file.
