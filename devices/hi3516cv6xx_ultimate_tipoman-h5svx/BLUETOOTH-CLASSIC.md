# TipoMan H5SVX: classic Bluetooth (BR/EDR) on the AIC8800D80 dongle

Research done on 2026-12-09 on the camera, with a laptop as the test peer.

**Result: classic Bluetooth does not work on this dongle.** The controller ships LE-only.
The block that rejects classic commands can be opened, and the controller then accepts
them, but it never sends or receives a classic packet, and enabling classic scanning
breaks Bluetooth LE until the dongle is power-cycled. Nothing for classic Bluetooth is in
the image. Bluetooth LE works and is described in [NOTES.md](NOTES.md#bluetooth).

## Setup under test

| | |
|---|---|
| dongle | AIC8800D80 USB, `a69c:8d80` before its firmware loads, `a69c:8d81` after |
| chip id | the loader logs `chip_id=c7`, so it loads the "H" Wi-Fi firmware (`fmacfw_8800d80_h_u02.bin`) |
| controller | HCI 5.4, manufacturer 2875, address `6C:D5:52:7E:C6:4D`, local name `AIC8820` |
| kernel | 5.10.221, in-tree `btusb` on the two HCI interfaces, `CONFIG_BT_BREDR` off |
| host stack | BlueZ 5.72; the classic tests used raw HCI commands (`hcitool cmd`) and `hcidump` |
| driver | `aic8800-openipc` 0e218ed (vendor release 2024-09-29, `rwnx v6.4.3.0`) |
| peer | a laptop with its own adapter; it receives the camera's LE advertising at -32 dBm |

Two firmware sets were used:

| | in this image | newer |
|---|---|---|
| source | `aic8800-openipc` 0e218ed | [radxa-pkg/aic8800](https://github.com/radxa-pkg/aic8800) at 09e8436, `src/USB/driver_fw/fw/aic8800D80` |
| Bluetooth patch version | Sep 20 2024, git 60e9303 | Aug 01 2025, git a26f071 |
| `fw_patch_8800d80_u02.bin` | 28240 bytes, SHA-256 `8249567f…` | 32700 bytes, SHA-256 `f0e2f5bb…` |
| `fw_patch_8800d80_u02_ext0.bin` | 11052 bytes | 16136 bytes |
| `fw_patch_table_8800d80_u02.bin` | 1176 bytes | 1384 bytes |
| `fmacfw_8800d80_h_u02.bin` (Wi-Fi) | MD5 `33f92b12…` | MD5 `c1c1d396…`, version `Dec 05 2025 - g586bc1e8` |

`fw_adid_8800d80_u02.bin` is the same file in both.

## What the stock controller does

It reports itself as LE-only and rejects every classic command:

| command | reply |
|---|---|
| Read Local Supported Features | `00 00 00 00 60 00 00 00`: "BR/EDR Not Supported" and "LE Supported" |
| Write Scan Enable, Read Scan Enable | status `0x01`, Unknown HCI Command |
| Inquiry | Command Status `0x01` |
| Read Local Name, Read Class of Device | status `0x01` |

The chip's datasheet lists BR/EDR, so the limit is in firmware. The rejection comes from the
Bluetooth patch blob, `fw_patch_8800d80_u02.bin`, which `aic_load_fw` uploads to the
controller's RAM at `0x1e0000`.

## Opening the block

The [le2nerd/aic8800d80-classic](https://github.com/le2nerd/aic8800d80-classic) project
documents two Thumb-2 instructions in that blob as the gate for the classic command groups,
and replaces them in memory as the blob is uploaded:

| blob | offset | stock | patched | instruction |
|---|---|---|---|---|
| 2024 (this image) | `0xF5E` | `12 f0 91 0f` | `12 f0 00 0f` | `tst.w r2, #0x91` → `tst.w r2, #0` |
| | `0xFBA` | `41 f2 05 03` | `4f f6 99 43` | `movw r3, #0x1005` → `movw r3, #0xfc99` |
| 2025 | `0xCB6` | same | same | |
| | `0xD12` | same | same | |

The project gives the offsets for the 2025 blob only. The 2024 offsets were found by
searching for the same byte patterns; each occurs exactly once, and the disassembly around
them matches:
- The first instruction tests a mask of command groups. When it matches, the code that
  follows appears to send a reply with status 1. With the mask at 0 it never matches.
- The second compares the opcode against `0x1005` (Read Buffer Size). The replacement
  value is a vendor opcode that no host sends.

Here the patch was applied to a copy of the blob, not in the driver:

```python
d = bytearray(open("fw_patch_8800d80_u02.bin", "rb").read())
for off, old, new in ((0xF5E, "12f0910f", "12f0000f"), (0xFBA, "41f20503", "4ff69943")):
    assert d[off:off+4] == bytes.fromhex(old)
    d[off:off+4] = bytes.fromhex(new)
open("patched.bin", "wb").write(d)
```

## Test rig: no reflash needed

GPIO 0 switches the dongle's power, and `aic_load_fw` uploads the firmware again each time
the dongle appears. So a firmware variant can be tried from RAM:

```sh
cp -r /lib/firmware/aic8800D80 /tmp/fw                 # then replace files in /tmp/fw
mount --bind /tmp/fw /lib/firmware/aic8800D80
ifdown wlan0
gpio clear 0; sleep 3; gpio set 0                      # dongle off, then on
# wait for /sys/class/bluetooth/hci0, then:
/etc/wireless/usb aic8800-generic-usb; ifup wlan0
logread | grep 'patch version'                         # which blob was loaded
```

`umount /lib/firmware/aic8800D80` and another power-cycle return to stock. A reboot clears
everything.

Two things to know:
- The first power-cycle coincided with an out-of-memory kill of `majestic`. Its supervisor
  restarted it. The cause was not established.
- To try other antenna modes, `aic_load_fw` was rebuilt with the `btmode` value as a module
  parameter and swapped in with `rmmod`/`insmod`. That build is not in the repo.

Checks used after each change:

| check | how |
|---|---|
| LE receive on the camera | count LE Advertising Reports in `hcidump` during a 6 s `bluetoothctl scan on`; normally 4 to 7 |
| LE transmit from the camera | advertise from `bluetoothctl`, read the RSSI on the laptop; normally -31 to -34 dBm |
| classic inquiry of the camera | `hcitool scan --flush` on the laptop |
| classic page of the camera | `sdptool browse 6C:D5:52:7E:C6:4D` on the laptop, with `hcidump` running on the camera |

Classic bring-up on the camera, as raw HCI commands (the sequence the community project
runs in its driver):

```sh
hcitool cmd 0x03 0x0001 ff ff ff ff ff ff ff ff        # Set Event Mask: everything
hcitool cmd 0x03 0x001a 00                             # Write Scan Enable: off
hcitool cmd 0x03 0x001c 12 00 12 00                    # Write Page Scan Activity
hcitool cmd 0x03 0x0024 0c 01 1c                       # Write Class of Device
hcitool cmd 0x03 0x001a 03                             # Write Scan Enable: inquiry + page
```

## What happens with the block open

The controller accepts the classic commands:
- Write Scan Enable returns success, Read Scan Enable reads back `03`, and `hciconfig` shows
  `PSCAN ISCAN`.
- Read Buffer Size returns 1021-byte ACL packets, 9 of them.
- Read Local Name returns `AIC8820`.
- Read Local Supported Features is unchanged; it still says "BR/EDR Not Supported".
- With no classic command sent, LE is unaffected: 5 advertising reports, the same as stock.

But nothing classic reaches the air, in either direction:

| test | result |
|---|---|
| laptop inquiry, camera in inquiry scan | The laptop finds three other classic devices in the room, never the camera. |
| laptop pages the camera, camera in page scan | `Host is down`. The camera's controller reports no event at all, not even a Connection Request. |
| camera inquiry, laptop discoverable | Command Status success, then Inquiry Complete with no results. It also finds none of the three devices the laptop finds. |
| camera Create Connection to the laptop | Command Status success; no Connection Complete within 8 s. |

And classic scanning damages LE:
- With page scan on, LE advertising reports on the camera drop from 5 to 0–2. With inquiry
  scan on as well, they drop to 0.
- Turning the scans off again does not bring LE back. The camera hears nothing and the
  laptop no longer hears its advertising, until the dongle is power-cycled.
- Once, the controller stopped answering: `Bluetooth: hci0: command 0x0c1a tx timeout`.

## Variants tried

Every row used a gate-opened blob and the bring-up above, then the laptop inquiry and page.
All of them gave the same result: the camera was not found and the page failed with
`Host is down`. Wherever LE reception on the camera was measured afterwards, it was at 0.

| firmware | Wi-Fi | `btmode` | LE before the classic test (camera reports / RSSI at the laptop) |
|---|---|---|---|
| 2024 | connected | 5 | 4 / -34 dBm |
| 2024 | driver loaded, interface down | 5 | not measured |
| 2024, HCI Reset between two bring-ups | connected | 5 | not measured |
| 2024 | connected | 0 | 6 / -33 dBm |
| 2024 | connected | 1 | 0 / not heard |
| 2024 | connected | 2 | 2 / not heard |
| 2024 | driver unloaded | 5 | 7 / -32 dBm |
| 2024 | driver unloaded | 2 | 0 / -64 dBm |
| 2025, complete set | connected | 5 | 5 / -32 dBm |
| 2025 Bluetooth blobs, 2024 Wi-Fi firmware | connected | 5 | 4 / not heard |

Notes on the table:
- `btmode` is the loader's antenna mode: 0 Bluetooth only with a switch, 1 Wi-Fi/Bluetooth
  combo, 2 Bluetooth only without a switch, 5 Bluetooth only with a shared antenna. The
  loader's default for this chip is 5. LE works both ways only in modes 0 and 5.
- The last row was tested by inquiry only. That mix is broken anyway: LE transmit stops and
  the camera's Wi-Fi gets a different IP address. Use the 2025 files as a complete set or not
  at all.
- The complete 2025 set works for Wi-Fi and LE with the driver in this image. Wi-Fi
  reconnected on 5 GHz with no ping loss.

## The chip's own capability register

The vendor's Bluetooth driver (`aic_btusb`, not used here) reads register `0x40500000` at
start and takes a "dual mode" flag from bit 27. Read on this dongle with the vendor debug
command:

```sh
hcitool cmd 0x3f 0x0001 00 00 50 40 20 04              # -> 20 88 C7 73
```

The value is `0x73C78820`: chip id `0xC7`, and **bit 27 is 0**. If the vendor's meaning for
that bit is right, this chip is not marked as dual-mode, which would explain the result.

That reading is not confirmed:
- Bit 26, which a commented-out line in the same driver calls "bt enable", is also 0, and
  Bluetooth LE clearly works.
- The driver computes the flag with a logical AND (`(rd_data >> 27) && 0x01`), so it reads
  as set on any chip with one of bits 27–31 set, and it uses the flag nowhere else.

## Difference from the community project

The project reports classic working on a Sipeed Longan Pi 3H with kernel 6.18. What differs
from this test:

| | project | here |
|---|---|---|
| Bluetooth transport driver | vendor `aic_btusb`, `btusb` blacklisted | kernel `btusb` |
| how the gate is opened | in the loader, in memory | a patched copy of the blob; same bytes |
| feature bits | rewritten in the driver so the kernel treats the controller as dual-mode | not rewritten; raw HCI used instead |
| kernel | BR/EDR enabled | `CONFIG_BT_BREDR` off |
| firmware | 2025 | 2024 and 2025 |
| `btmode` | 5 | 0, 1, 2, 5 |
| chip id | not stated | `0xC7` |

The kernel-side differences should not matter for these tests: a page or an inquiry answered
by the radio shows up as an HCI event whether or not the host stack would then accept the
connection, and none arrived.

## Not tried

- The vendor `aic_btusb` driver on the camera. Reading its source turned up no command that
  switches the controller to dual mode, only the register read above, but it was not built
  or run here.
- `btmode` 3 and 4, the test modes.
- A second dongle. Whether every `a69c:8d80` dongle behaves like this one, or only chip id
  `0xC7`, is unknown.
- A second test peer. The laptop is a good control for its own side: it finds other classic
  devices and hears the camera's LE.

## If classic Bluetooth is needed

Use different hardware: a dongle whose stock firmware reports BR/EDR. The board has one USB
port (see [NOTES.md](NOTES.md#usb)), so that means a hub, or replacing this dongle with a
combined Wi-Fi/Bluetooth one that is dual-mode as shipped. The kernel would then also need
`CONFIG_BT_BREDR`, and the image the classic tools that the exclude list removes now
(`sdptool`, `rfcomm`, `l2ping`).

## Sources

- [le2nerd/aic8800d80-classic](https://github.com/le2nerd/aic8800d80-classic): the gate
  offsets and the bring-up sequence
- [radxa-pkg/aic8800](https://github.com/radxa-pkg/aic8800): the 2025 firmware set and the
  vendor `aic_btusb` source
- [AIC8800D80 datasheet](https://serv.aicsemi.com/redmine/attachments/download/2448/AIC8800D80_Datasheet_v1.0.1.pdf):
  lists BR/EDR and BLE
