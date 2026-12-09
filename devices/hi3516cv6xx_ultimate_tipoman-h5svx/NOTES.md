# TipoMan H5SVX: hardware notes

The CV613 + IMX335 (2-lane) board, with 16 MB NOR, an SD slot and an AIC8800D80 USB Wi-Fi
dongle. These notes come from two sources:
- **stock:** the vendor firmware (its `hw.cfg`, U-Boot environment, device tree and the
  `xrscam` app)
- **live:** this OpenIPC build running on the board

Rows marked **verified** were checked on hardware. Everything else is the stock firmware's
claim and has not been tested.

## Connectors

From the vendor's pinout picture. The GPIO column is matched from the stock `hw.cfg`; only the
rows marked **verified** were checked on the board.

| connector | pin | label | what it is |
|---|---:|---|---|
| CN1 | 1 | Reset | probably the reset-button line (GPIO 62) |
| CN1 | 2 | LED | probably the network LED (GPIO 38) |
| CN1 | 3-6 | TX-, TX+, RX-, RX+ | Ethernet |
| CN1 | 7, 8 | GND, 12V | power |
| CN2 | 1, 2, 3 | AF-TX, AF-RX, GND | UART0 (`ttyAMA0`), the autofocus lens link; **verified**: `lensd` talks to the lens on it. It is also the kernel console |
| CN3 | 1, 2 | 3.3V, GND | clock battery |
| CN4 | 1, 2 | GND, Audio-out | line-level audio out |
| CN5 | 1, 2 | Speaker+, Speaker- | speaker amp output (amp enable: GPIO 12) |
| CN6 | 1, 2 | MIC-, MIC+ | microphone |
| CN7 | 1 | PWM | probably the IR LEDs (GPIO 10, PWM1 channel 2) |
| CN7 | 2 | Alarm-out | probably the same net as CN8 pin 3 (GPIO 11) |
| CN7 | 3 | CDS | light sensor (GPIO 63) |
| CN7 | 4 | Dual-led | the white-LED line, GPIO 8, active high (PWM1 channel 1); **verified**: `ipctool gpio set 8 1` lights an LED on it |
| CN8 | 1 | Alarm IN | GPIO 13 |
| CN8 | 2 | GND | |
| CN8 | 3 | Alarm-out | GPIO 11; **verified** |
| CN9 / CN10 | | SD card slot, reset button | the reset button is GPIO 62 |

The stock firmware defines only one alarm output (`alarm_out_num = 1`), so the two Alarm-out
pins are most likely one net.

## GPIO numbering

GPIO number = bank × 8 + bit. That is the numbering `ipctool`, sysfs (`/sys/class/gpio/gpioN`;
the gpiochip bases are static 0, 8, 16, …) and the stock `hw.cfg` all use.

The PL061 banks sit at `0x11090000 + bank × 0x1000`:
- direction register at `+0x400` (1 = output)
- data register at `+(4 << bit)`, masked to that one bit

A pad is only connected to its GPIO when its pad-mux register selects the GPIO function. The
low nibble of the register is the function. `ipctool gpio set N V` muxes the pad, makes the pin
an output and writes the value. `ipctool gpio mux N [function]` shows or sets the pad function.

## Pin map

The stock `hw.cfg` fields are `pin, active level, direction (0 out / 1 in), initial value`. The
board profile is picked by `dev_hwid` in the stock `usr/etc/load_modules`; `hw.cfg`, `hw0` and
`hw1` are the H5SVX.

| GPIO | bank_bit | pad register | function on this board | stock hw.cfg | status |
|---:|---|---|---|---|---|
| 0 | GPIO0_0 | | Wi-Fi power, active high | `wifi_gpio 0,1,0,100` | **verified**: low drops the dongle off the USB bus |
| 1 | GPIO0_1 | `0x10260004` | IR-cut input A | `ircut_gpio_p 1,1,0,0` | **verified** |
| 6 | GPIO0_6 | `0x11130030` | HE2866 PTZ driver enable; Ethernet link LED | `he2866_en_gpio 6,1,0,0` | |
| 7 | GPIO0_7 | `0x11130034` | Ethernet activity LED | | |
| 8 | GPIO1_0 | `0x1113003c` | white LED (CN7 pin 4), active high, PWM 1 | `light_wt_gpio 8,1,0,0`, `light_wt_pwm 1` | **verified** (as a GPIO) |
| 9 | GPIO1_1 | `0x11130048` | IR-cut input B | `ircut_gpio_n 9,1,0,0` | **verified** |
| 10 | GPIO1_2 | `0x11130040` | IR LEDs, active high, PWM 2 | `light_ir_gpio 10,1,0,0`, `light_ir_pwm 2` | |
| 11 | GPIO1_3 | `0x11130044` | **ALARM-OUT** terminal | `alarm_gpio_out0 11,1,0,0` | **verified** (as a GPIO, with the pad mux below) |
| 12 | GPIO1_4 | `0x11130004` | speaker amp enable, active low | `speak_gpio 12,0,0,1` | |
| 13 | GPIO1_5 | `0x11130000` | **ALARM-IN** terminal | `alarm_gpio_in0 13,1,1,-1` | |
| 28 | GPIO3_4 | | SD card power | `sdcard_gpio 28,0,0,1` | |
| 38 | GPIO4_6 | | network LED | `light_net_gpio 38,0,0,0` | |
| 39 | GPIO4_7 | | LED power | `light_power_gpio 39,0,0,1` | |
| 60 / 61 | GPIO7_4 / 7_5 | `0x11130054` / `0x11130050` | HE2866 SCL / SDA | `he2866_scl_gpio 60`, `he2866_sda_gpio 61` | |
| 62 | GPIO7_6 | `0x1113004c` | reset button | `reset_gpio 62,0,1,-1` | |
| 63 | GPIO7_7 | | light sensor (CDS) | `cds_gpio 63,0,1,0` (`cds_type 0`) | |

Other stock settings:
- `ircut_hold_ms 150`
- `expwm_mask 0x18000`
- `motor_ctltype 1` (the HE2866)
- `zram_en 1`, size 8

The stock U-Boot environment adds:
- `hwcfg_alarm_out0_level=0`: the vendor's `hwcfg_customize` uses this to make ALARM-OUT
  active low
- `hwcfg_light_white_level=1`

### IR-cut (verified)

The IR-cut is a two-input H-bridge on GPIO 1 and GPIO 9:
- To move the filter, drive one input high with the other actively driven low, hold for
  150 ms, then drive both low.
- Pulsing one pin while the other is left as an input does nothing. That made a single-pin
  scan look as if pin 1 were dead.
- Which pin means "day" is still unconfirmed. `nightmode` assumes DAY=1, NIGHT=9.

On this branch:
- [`/usr/bin/nightmode`](general/overlay/usr/bin/nightmode) switches it without majestic.
- `customizer.sh` sets `nightMode.irCutPin1/2` to 1/9 for majestic.

### ALARM-OUT as a GPIO (verified)

Pad 11's register resets to function 0 (JTAG_TCK). The stock U-Boot writes `0x1202` (function 2
= GPIO1_3); OpenIPC does not.
[`S71flashpin`](general/overlay/etc/init.d/S71flashpin) writes it at boot and leaves the pin as
an input. Drive it with `ipctool gpio set 11 1`.

## PWM

The kernel exposes two PWM controllers:
- `pwmchip0` = `11029000.pwm` (PWM0), 3 channels
- `pwmchip3` = `11080000.pwm` (PWM1), 8 channels

Pads that can carry PWM1 (function 7 of each pad register):

| pad / GPIO | register | PWM1 channel | on this board |
|---:|---|---:|---|
| 8 | `0x1113003c` | 1 | white-LED line (CN7 pin 4) |
| 10 | `0x11130040` | 2 | IR LEDs |
| 11 | `0x11130044` | 3 | ALARM-OUT |

The stock firmware dims the IR and white LEDs this way (`light_ir_ctltype 1`, `light_wt_ctltype 1`);
the network and power LEDs (GPIO 38, 39) are on/off only.

Measured on the board, from the PWM1 registers: the timer runs at **1 MHz**, so one step is
1 µs. The driver accepts periods down to 1 µs, but the number of brightness steps is the period
in microseconds: 1000 steps at 1 kHz, 100 at 10 kHz, 50 at 20 kHz, 10 at 100 kHz.

```sh
devmem 0x1113003c 32 0x1107              # pad 8: GPIO1_0 -> PWM1_OUT1
cd /sys/class/pwm/pwmchip3
echo 1 > export
echo 50000 > pwm1/period                 # 20 kHz, in nanoseconds
echo 15000 > pwm1/duty_cycle             # 30 %
echo 1 > pwm1/enable
```

Write `0x1100` to the pad register to hand the pin back to the GPIO. The register values were
read with the pad still on GPIO; the pin itself has not been driven with PWM yet.

## UARTs

The SoC has three PL011 UARTs:
- `uart@11040000` = `ttyAMA0`
- `uart@11041000` = `ttyAMA1`
- `uart@11042000` = `ttyAMA2`

All three are enabled in the stock device tree and in this build. Only UART0 is routed to pins
(pads 2/3, connector CN2). It is the 115200 kernel console, and `lensd` also uses it to drive
the autofocus lens, so it is not free for another device. UART1 and UART2 have no pad muxed to them, so their tx/rx
counters stay at 0.

The stock app (`xrscam`) supports RS-485 on `/dev/ttyAMA0-3`, but this model's config has
`RS485Num 0`. The stock firmware never used a second UART either.

Every pad that can carry UART1 or UART2 already has a job on this board:

| signal | pad (mux) | what it costs |
|---|---|---|
| UART2_RXD | 13 (func 3 at `0x11130000`) | ALARM-IN |
| UART2_RXD | 9 | IR-cut |
| UART2_RXD | 29, 35 | SD card detect, SD DATA2 |
| UART2_TXD | 62 (func 5 at `0x1113004c`) | reset button |
| UART2_TXD | 12 | speaker amp enable |
| UART2_TXD | 28, 30 | SD power, SD DATA1 |
| UART1_RXD | 6 (func 5 at `0x11130030`) | HE2866 enable, Ethernet link LED |
| UART1_RXD | 33 | SD CMD |
| UART1_TXD | 7 (func 5 at `0x11130034`) | Ethernet activity LED (pad 7 func 4 is USB2_PWREN) |
| UART1_TXD | 34 | SD DATA3 |

- UART1 RTS/CTS are on pads 63/8 and 35/28.
- The registers at `0x11130010/14` (UART2 on unnumbered pads) are probably not bonded on this
  package.
- Pad 11 (ALARM-OUT) has no UART function.

The least costly option is UART2 split across the two terminals. It keeps the IR-cut, audio
and SD card, and costs ALARM-IN and the reset button. Not yet tried:

```sh
ipctool gpio mux 13 UART2_RXD     # ALARM-IN terminal -> RX
ipctool gpio mux 62 UART2_TXD     # reset-button pad  -> TX (solder at the button)
stty -F /dev/ttyAMA2 115200 raw -echo
```

Caveats:
- The ALARM-IN input circuit (a divider or an optocoupler) may invert the signal or limit the
  baud rate.
- Pressing the reset button shorts TX to ground.

The alternatives are:
- UART1 on pads 6/7 (`/dev/ttyAMA1`)
- a USB-serial adapter: it needs a hub (see USB), plus `CONFIG_USB_SERIAL`/`CONFIG_USB_ACM`
  as modules. Both are off in the board kernel config, and the kernel partition has only
  ~27 KB free.

## Audio

There is speaker output through the CV610's internal codec (`aiao@17c00000`), and this build
loads its drivers: `open_acodec`, `open_aio`, `open_ai`, `open_ao`, giving `/dev/acodec` and
`/dev/aio`.

The speaker amp is enabled by GPIO 12, active low. The vendor SDK's `amp_unmute_pin_mux` drives
GPIO 12 high at boot, which mutes this board's amp. To unmute it, use one of:
- `ipctool gpio set 12 0`
- in majestic, `audio.speakerPin 12` and `audio.speakerPinInvert true`

Using pad 12 for UART2 TX costs the speaker.

## USB

The board has one USB 2.0 port (`usb20drd@10300000`, xHCI; `dr_mode "otg"`, high speed). Live:
- `usb1` (1d6b:0002) has `maxchild=1`.
- The AIC8800D80 is plugged straight into it (1-1, a69c:8d81 once its firmware is loaded), with
  no hub.
- `usb2`, the SuperSpeed side, has 0 ports.

So:
- **Hub:** any second USB device, including another Wi-Fi dongle, needs a hub on that port.
  Check first whether GPIO 0 (Wi-Fi power) also switches the port's 5 V.
- **Device mode:** gadget/device mode is not enabled in the kernel (`CONFIG_USB_GADGET`
  off), even though the controller is OTG.

## Bluetooth

The AIC8800D80 dongle also carries Bluetooth. After `aic_load_fw` uploads its firmware the
device (a69c:8d81) has two HCI interfaces (class e0/01/01) next to the Wi-Fi one.

### Bluetooth LE (verified)

- The kernel's own `btusb` drives it; the vendor `aic_btusb` is not needed. The board kernel
  config builds `CONFIG_BT` (LE only) and `CONFIG_BT_HCIBTUSB` as modules, and `/etc/modules`
  loads `btusb` at boot.
- BlueZ 5.72 (`bluetoothd`, `bluetoothctl`, `gatttool`, `hciconfig`, `hcitool`, `hcidump`) is
  in the image. `/etc/bluetooth/main.conf` sets `AutoEnable=true`, without which the adapter
  stays powered off.
- Scanning, advertising, a GATT connection from a phone and LE Secure Connections pairing
  (numeric comparison) all worked. Wi-Fi on 5 GHz stayed up with no ping loss.
- `hcitool lescan` fails with an I/O error once `bluetoothd` has powered the adapter (it uses
  the legacy scan commands, the kernel the extended ones). Use `bluetoothctl`.
- `bluetoothctl` does not list advertisers without the discoverable flag (beacons).
  `hcidump` shows them.
- An overlay that carries its own `/etc/passwd` hides the image's `dbus` user, and
  `dbus-daemon` then does not start. Append the line from `/rom/etc/passwd`.

### Classic Bluetooth (BR/EDR): does not work on this dongle

The controller reports `BR/EDR Not Supported` and answers every classic HCI command with
`Unknown HCI Command`. The block is in the vendor's Bluetooth patch
(`fw_patch_8800d80_u02.bin`). Opening it makes the controller accept the classic commands,
but no classic packet gets through in either direction, and enabling page or inquiry scan
stops LE as well until the dongle is power-cycled. Nothing for classic is in the image.

The full research, with the patch offsets, the test rig and every variant tried, is in
[BLUETOOTH-CLASSIC.md](BLUETOOTH-CLASSIC.md).

## Flash layout (stock)

`mtdparts=sfc:256K(uboot),64K(env),13952K(rootfs),2M(data),64K(devinfo)`

The stock console is `ttyAMA0,115200`. OpenIPC uses its own 16 MB layout.
