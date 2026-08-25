# AJAZZ Keyboard for Omarchy

A native Omarchy Quattro top-bar controller for the AJAZZ AK820 MAX keyboard.
Choose a lighting effect, full RGB color, brightness, speed, direction, and
rainbow mode without running the Windows driver.

## Requirements

- Omarchy Quattro on Linux
- Python 3; the backend uses only the standard library
- udev and Linux hidraw support
- AJAZZ AK820 MAX connected over USB, Bluetooth, or the 2.4 GHz dongle
- Wired identity `0C45:8009` with HID collection `FF13:0001`
- Bluetooth identity `0C45:FEFE`, receiver `05AC:024F`

No Python packages, external services, remote builds, or second Quickshell
process are required.

Wired mode is the verified path: it advertises the vendor RGB collection
directly. Bluetooth and the 2.4 GHz receiver hide that collection from their
descriptors, so the helper sends the same feature-report transaction directly
to those nodes. If a firmware rejects it, the apply fails with an explicit
message and nothing else is touched. Use `bin/ajazz-keyboard-probe` (with
sudo) to test both wireless strategies against your unit.

## Install

Install the plugin through Omarchy's transactional Git installer:

```sh
omarchy plugin add https://github.com/ESHAYAT102/ajazz-keyboard-omarchy-plugin.git --enable
```

The RGB interfaces are root-owned by default. Install the included udev rule to
grant the active desktop session access to the wired lighting interface and to
the Bluetooth/receiver hidraw nodes:

```sh
PLUGIN_DIR="$HOME/.config/omarchy/plugins/esh.ajazz-keyboard"
sudo install -Dm644 "$PLUGIN_DIR/udev/70-ajazz-ak820.rules" \
  /etc/udev/rules.d/70-ajazz-ak820.rules
sudo udevadm control --reload-rules
```

Reconnect the keyboard (or re-pair it) after installing the rule so the new
permissions apply. The panel detects the supported device automatically in
every connection mode.

## Usage

- Left-click the keyboard icon to open or close the panel.
- Press Escape to close the panel.
- Select an effect from the dropdown.
- Pick a color visually or enter `#RRGGBB` in the hex field.
- Adjust brightness, speed, direction, and rainbow mode in the panel.
- Scroll over the bar icon to adjust brightness.
- Right-click the bar icon to toggle lighting power.

The plugin can also be opened and closed through the standard shell lifecycle:

```sh
omarchy-shell shell summon esh.ajazz-keyboard '{}'
omarchy-shell shell hide esh.ajazz-keyboard
```

## Backend diagnostics

The bundled helper can inspect the connection without writing to hardware:

```sh
PLUGIN_DIR="$HOME/.config/omarchy/plugins/esh.ajazz-keyboard"
"$PLUGIN_DIR/bin/ajazz-keyboard" status
"$PLUGIN_DIR/bin/ajazz-keyboard" diagnose
"$PLUGIN_DIR/bin/ajazz-keyboard" apply --effect static --color '#ff3158' --dry-run
```

To test whether your unit accepts lighting commands over Bluetooth or the
dongle, run the probe while connected in that mode and watch the LEDs:

```sh
sudo "$PLUGIN_DIR/bin/ajazz-keyboard-probe"
```

The helper refuses writes unless the device identity matches one of the three
verified AJAZZ IDs (`0C45:8009`, `0C45:FEFE`, `05AC:024F`). It never opens the
standard keyboard input interfaces of unrelated devices.

## Remove

Remove the plugin through Omarchy:

```sh
omarchy plugin remove esh.ajazz-keyboard
```

The privileged udev rule and optional saved lighting state are separate from the
Git checkout. Remove them explicitly if they are no longer wanted:

```sh
sudo rm -f /etc/udev/rules.d/70-ajazz-ak820.rules
sudo udevadm control --reload-rules
rm -rf "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/plugins/esh.ajazz-keyboard"
```

Reconnect the keyboard once after removing the rule.

## Development

Validate the repository root and QML entry points before publishing:

```sh
omarchy plugin validate .
/usr/lib/qt6/bin/qmllint -I "$OMARCHY_PATH/shell" \
  BarWidget.qml Panel.qml Service.qml ColorPicker.qml
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v
```

The protocol tests cover report size, command order, control markers, RGB and
parameter offsets, state persistence, and the captured `AA 55` trailer.

## Protocol

The implementation follows the vendor driver's 35 ms pacing and captured
feature-report transaction:

1. `04 18` start, then feature readback
2. `04 13` mode preamble with byte 8 set to `01`, then readback
3. 64-byte effect payload
4. `04 02` save, then readback
5. `04 F0` finish, then readback

At the Linux hidraw boundary every feature transfer is prefixed with report ID
zero, producing a 65-byte ioctl buffer for the unnumbered 64-byte report.

Wireless transports receive the identical transaction. Because their
descriptors do not advertise the vendor collection, the first apply doubles as
the acceptance test: a rejected transaction surfaces as an error in the panel,
while a successful one proves the firmware routes feature reports over that
link.

## License

MIT. See [LICENSE](LICENSE).
