# Raspberry Pi 5 Programmer, Debugger & UART Bridge for TI CC26x2R1

Turn a **Raspberry Pi 5** (running Raspberry Pi OS Lite 64-bit) into a complete, LAN-connected replacement for the onboard XDS110 debugger and USB-UART backchannel on a **TI LAUNCHXL-CC26X2R1** (CC2642R1 / CC2652R1)—whether the XDS110 half is dead or you simply want a remote JTAG + UART bench setup.

## Guides

- **[Setup Guide](SETUP_GUIDE.md)** — One-time hardware safety checks, exact Pi 5 ↔ LaunchPad wiring, fresh Raspberry Pi OS Lite (64-bit) configuration, OpenOCD + `ser2net` services, and Windows PC setup.
- **[Programming Guide](PROGRAMMING_GUIDE.md)** — Day-to-day TI CCS build workflow, one-command flashing (`flash.cmd`), VS Code `Cortex-Debug` (F5 breakpoints/stepping), 115200 raw binary UART streaming (Python & MATLAB), SysConfig rules, and troubleshooting.

---

## Architecture Overview

```text
+-----------------------------------+       LAN / SSH       +--------------------------------------+     3.3 V Wires     +------------------------+
|            Windows PC             | <===================> |            Raspberry Pi 5            | <=================> |   LAUNCHXL-CC26X2R1    |
|                                   |                       |    (Raspberry Pi OS Lite 64-bit)     |                     |  (Target Half Only)    |
|  1. Build: TI CCS + SimpleLink    |                       |                                      |                     |                        |
|     -> produces firmware .out/.hex|                       |  A. OpenOCD (linuxgpiod + ti_cc26x2) |  4-wire JTAG + RST  |  TCK, TMS, TDI, TDO,   |
|                                   |   SCP + TCL (:6666)   |     - GDB Server   :3333             | ==================> |  RST                   |
|  2. Flash: windows/flash.cmd      | --------------------> |     - Telnet CLI   :4444             |  (GPIO 17,27,22,23  |                        |
|     (+ automatic GPIO 5 hard RST) |                       |     - TCL RPC      :6666             |   + GPIO 5 RST)     |                        |
|                                   |                       |                                      |                     |                        |
|  3. Debug: VS Code Cortex-Debug   |   GDB over TCP (:3333)|                                      |                     |                        |
|     (arm-none-eabi-gdb)           | <-------------------> |                                      |                     |                        |
|                                   |                       |                                      |                     |                        |
|  4. Binary UART (115200 8N1)      |   Raw TCP (:4000)     |  B. UART Bridge (/dev/ttyAMA0)       |   3.3 V UART0       |  DIO2 (MCU RX),        |
|     Python / MATLAB tcpclient     | <-------------------> |     - ser2net      :4000 (8-bit raw) | <=================> |  DIO3 (MCU TX) + 3V3   |
+-----------------------------------+                       +--------------------------------------+                     +------------------------+
```

## Network Ports & Services on the Pi 5

| Service | Transport / Driver | Default Port | Purpose |
| :--- | :--- | :---: | :--- |
| `openocd-cc26x2.service` | `linuxgpiod` (`gpiochip0`, 4-wire JTAG) | `3333` | Remote GDB server for VS Code `Cortex-Debug` |
| `openocd-cc26x2.service` | OpenOCD Telnet interface | `4444` | Interactive OpenOCD debug console |
| `openocd-cc26x2.service` | OpenOCD machine TCL interface | `6666` | Used by `_flash.ps1` via SSH for one-command flashing |
| `ser2net.service` | Raw TCP ↔ `/dev/ttyAMA0` (`115200n81`) | `4000` | 8-bit transparent binary UART stream (Python / MATLAB) |

## Verified Environment

| Component | Verified Version / Setting |
| :--- | :--- |
| **Target Board** | TI `LAUNCHXL-CC26X2R1` (CC2642R1 / CC2652R1, all central isolation jumpers removed) |
| **Pi Hardware & OS** | Raspberry Pi 5, Raspberry Pi OS Lite 64-bit (Debian 13 `trixie`, kernel `6.18.60+rpt-rpi-2712`) |
| **RP1 GPIO Controller** | `gpiochip0 [pinctrl-rp1]` (`54 lines`; `/dev/gpiochip4 -> gpiochip0`) |
| **OpenOCD** | `0.12.0+rpt20250909.cd4873400-1` (`0.12.0+dev-snapshot`) with built-in `linuxgpiod { jtag swd }` |
| **UART Bridge** | `ser2net` (YAML v4 `/etc/ser2net.yaml`) on `/dev/ttyAMA0` (`GPIO 14/15`) at `115200n81` |
| **Windows Build & Debug** | TI Code Composer Studio + SimpleLink CC13xx/CC26xx SDK, VS Code `Cortex-Debug`, Arm GNU Toolchain `14.2 rel1` |

## Repository Layout

```text
rasp_pi_TI_mcu_programmer/
├── README.md                        # Architecture overview & links (this file)
├── SETUP_GUIDE.md                   # Complete Pi 5 + wiring + Windows one-time setup
├── PROGRAMMING_GUIDE.md             # Daily CCS + flash.cmd + VS Code F5 + UART workflow
├── flash.cmd                        # Root convenience shim -> windows/_flash.ps1
├── flash.ps1                        # Root PowerShell convenience shim -> windows/_flash.ps1
├── .vscode/
│   └── launch.json                  # Sample VS Code Cortex-Debug launch config
├── pi/
│   ├── openocd-cc26x2.cfg           # OpenOCD config (linuxgpiod + Standby wakeup + gdb-attach)
│   ├── openocd-cc26x2.service       # systemd unit for always-on OpenOCD on boot
│   └── ser2net.yaml                 # Raw 8-bit TCP:4000 <-> /dev/ttyAMA0 (115200n81)
└── windows/
    ├── _flash.ps1                   # Core SCP + OpenOCD TCL flash + GPIO 5 hardware reset script
    ├── flash.cmd                    # Recommended Windows CLI wrapper (calls _flash.ps1)
    ├── launch.json.template         # Copy into <ccs_project>/.vscode/launch.json
    ├── uart_example.py              # Python binary echo test (stdlib socket & pyserial)
    └── uart_example.m               # MATLAB binary tcpclient example
```
