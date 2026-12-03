# Setup Guide: Raspberry Pi 5 CC26x2R1 Programmer, Debugger & UART Bridge

This guide walks through setting up a **Raspberry Pi 5** (starting from a fresh **Raspberry Pi OS Lite 64-bit** SD card) and a **Windows PC** to program, debug, and stream 115200 binary UART from a **TI LAUNCHXL-CC26X2R1** (CC2642R1 / CC2652R1) with its XDS110 section isolated or dead.

> **Safety rule:** Leave the LaunchPad **completely disconnected** from the Pi 5 until **Section 4.5**, after UART0 and OpenOCD are configured.

---

## 1. Prerequisites & Flashing Raspberry Pi OS

In **Raspberry Pi Imager**:
1. Choose **Raspberry Pi 5** and **Raspberry Pi OS Lite (64-bit)** (tested on Debian 13 `trixie`, kernel `6.18.60`).
2. Open **OS Customisation** ("Edit Settings"):
   - Set a short hostname (examples below use `malindapi`, reachable on LAN as `malindapi.local`).
   - Set your username and password (examples below use `malinda`).
   - Configure Wi-Fi (or plug in Ethernet—Ethernet is recommended for lowest latency).
   - Enable **SSH** (password authentication).
3. Flash the SD card, boot the Pi 5 (with **no** LaunchPad wires attached yet), and SSH in from Windows PowerShell:
   ```powershell
   ssh malinda@malindapi.local
   ```

---

## 2. LaunchPad Hardware Prep & Pre-Power Safety Checks

Before wiring anything to your Pi 5 (especially if the XDS110 half died due to an electrical fault):

1. **Unplug USB** from the LaunchPad's micro-USB port and leave it permanently disconnected.
2. **Remove ALL central isolation jumpers** (`P4` / `J101`):
   `GND`, `5V`, `3V3`, `RXD`, `TXD`, `RST`, `TMS`, `TCK`, `TDO`, `TDI`, and any `XDS110 Power` / `VSENSE` jumper if fitted.
3. **Multimeter short check (power OFF):**
   - Measure resistance between **Target `3V3`** and **Target `GND`** on the LaunchPad.
   - Confirm it settles in the **kΩ range** (not a dead short `< 50 Ω`). Do the same for **Target `5V`** to `GND`. If there is a short on `3V3`, **do not connect it to the Pi 5**.
4. **Multimeter continuity check on `TDO` / `TDI` (power OFF):**
   - Check continuity between **Target `TDO`** (bottom/target row of the central isolation block) and **BoosterPack `DIO16`**.
   - Check continuity between **Target `TDI`** (bottom/target row of the central isolation block) and **BoosterPack `DIO17`**.
   - *(If your board revision left the 0 Ω isolation links unpopulated and does not beep, simply plug Pi `TDO` and `TDI` directly into BoosterPack `DIO16` and `DIO17` in the wiring table below.)*

---

## 3. Exact Pin-to-Pin Wiring Table

When connecting wires later (Section 4.5), connect **ONLY** to the **target-side (bottom) row** of the LaunchPad's central isolation header (the row closer to the CC26x2R1 IC / PCB antenna), or the outer BoosterPack headers.

| Signal | Pi 5 Physical Pin | Pi 5 BCM GPIO | LaunchPad Target Pin | Notes |
| :--- | :---: | :---: | :--- | :--- |
| **3.3 V Power** | **Pin 1** *(NOT Pin 2!)* | `3V3` | Target `3V3` | Powers target MCU (~10–30 mA) so I/O levels always match |
| **Ground (UART)** | **Pin 6** | `GND` | Target `GND` | Primary ground reference |
| **Ground (JTAG)** | **Pin 14** *(or Pin 20)* | `GND` | Target `GND` *(BoosterPack GND)* | Second ground keeps JTAG clock/data edges clean |
| **JTAG TCK** | **Pin 11** | `GPIO 17` | Target `TCK` | 4-wire JTAG clock |
| **JTAG TMS** | **Pin 13** | `GPIO 27` | Target `TMS` | 4-wire JTAG mode select |
| **JTAG TDI** | **Pin 15** | `GPIO 22` | Target `TDI` (`DIO17`) | Straight through (Pi TDI → Target TDI) |
| **JTAG TDO** | **Pin 16** | `GPIO 23` | Target `TDO` (`DIO16`) | Straight through (Target TDO → Pi TDO) |
| **Target Reset** | **Pin 29** | `GPIO 5` | Target `RST` (`RESET_N`) | Active-low; `GPIO 5` defaults to pull-up at Pi boot |
| **UART Pi TX → MCU RX** | **Pin 8** | `GPIO 14` (`TXD0`) | **`DIO2`** *(MCU UART0 RX)* | Connect directly to BoosterPack `DIO2` if unsure |
| **UART Pi RX ← MCU TX** | **Pin 10** | `GPIO 15` (`RXD0`) | **`DIO3`** *(MCU UART0 TX)* | Connect directly to BoosterPack `DIO3` if unsure |

### Critical Wiring Warnings
- **NEVER connect Pi Pin 2 or Pin 4 (`5V`)** to the CC26x2R1 `3V3` rail. Leave `5V` unconnected.
- **Avoid the LaunchPad UART silkscreen trap:** On the central isolation block, `RXD` / `TXD` labels reflect the XDS110 bridge direction (`<<` / `>>`), not the MCU's pin direction. In TI's SimpleLink SDK for `LAUNCHXL-CC26X2R1`, **`DIO2` = MCU UART0 RX** and **`DIO3` = MCU UART0 TX**. Wiring Pi Pin 8 (`GPIO 14`) to **`DIO2`** and Pi Pin 10 (`GPIO 15`) to **`DIO3`** on the outer BoosterPack header avoids accidental TX↔TX wiring.
- **Keep wires short:** Use jumper wires **≤ 15 cm** (6 in) and route them neatly alongside the `GND` wires.

---

## 4. Raspberry Pi 5 Software Setup

Run all commands in **Section 4** inside your SSH session on the Pi 5 (`malinda@malindapi:~ $`).

### 4.1 Install Tools & Inspect OS / RP1 GPIO Chip

```bash
sudo apt update && sudo apt install -y gpiod openocd ser2net
```

Inspect your OS, GPIO chip index, and user groups:

```bash
grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' /etc/os-release
uname -r
gpiodetect
ls -l /dev/gpiochip*
openocd -c "adapter list" -c "shutdown" 2>&1 | grep -iE 'gpiod|error'
find /usr/share/openocd -name '*cc26x2*' 2>/dev/null
id
```

**Verify in the output:**
- `gpiodetect` shows **`gpiochip0 [pinctrl-rp1]`** (on Raspberry Pi OS Trixie, `/dev/gpiochip4` is a symlink to `gpiochip0`; if a different OS/kernel reports `pinctrl-rp1` on `gpiochip4`, use `-chip 4` in `openocd-cc26x2.cfg`).
- `openocd` prints **`linuxgpiod     { jtag swd }`**.
- `/usr/share/openocd/scripts/target/ti_cc26x2.cfg` exists.
- `id` shows your user belongs to both **`gpio`** and **`dialout`**.

### 4.2 Enable `UART0` (`GPIO 14/15`) and Disable Linux Serial Console

On Pi 5, the OS debug console uses `/dev/ttyAMA10` (the dedicated 3-pin JST debug header), while `UART0` on `GPIO 14/15` maps to `/dev/ttyAMA0` and has no Bluetooth conflict. However, `/boot/firmware/cmdline.txt` often still contains `console=serial0,115200`—you **must** remove that so Linux never injects boot/login text into your MCU's `DIO2` (RX) binary stream.

```bash
# 1. Enable UART0 on GPIO 14/15 (/dev/ttyAMA0)
printf '\n[all]\ndtparam=uart0=on\n' | sudo tee -a /boot/firmware/config.txt

# 2. Disable Linux serial console on serial0
sudo raspi-config nonint do_serial_cons 1

# 3. Confirm console=serial0,115200 is GONE from cmdline.txt
cat /boot/firmware/cmdline.txt
```

### 4.3 Create `~/openocd-cc26x2.cfg` & Dry-Run Check

Copy [pi/openocd-cc26x2.cfg](pi/openocd-cc26x2.cfg) to `~/openocd-cc26x2.cfg` (or create it directly on the Pi):

```bash
cat <<'EOF' > ~/openocd-cc26x2.cfg
# Raspberry Pi 5 (RP1 / gpiochip0) 4-wire JTAG for TI CC26x2R1
adapter driver linuxgpiod

adapter gpio tck  17 -chip 0
adapter gpio tms  27 -chip 0
adapter gpio tdi  22 -chip 0
adapter gpio tdo  23 -chip 0

# Use Cortex-M vectreset (from ti_cc26x2.cfg) so the ARM Debug Power Domain stays powered
reset_config none
transport select jtag

# Expose GDB (:3333), Telnet (:4444), TCL (:6666) on LAN
bindto 0.0.0.0

source [find target/ti_cc26x2.cfg]

# Wake CC26x2 JTAG power domain from Standby before switching 2-pin cJTAG -> 4-pin JTAG
jtag configure cc26x2.jrc -event post-reset "runtest 50; sleep 30; ti_cjtag_to_4pin_jtag cc26x2.jrc"

# Auto-recover Debug Power Domain on GDB attach (e.g., after a GPIO 5 hardware reset)
cc26x2.cpu configure -event gdb-attach {
    jtag arp_init
    cc26x2.cpu arp_examine
    halt 1000
}
EOF
```

Run a dry-run syntax check (still with the LaunchPad disconnected):

```bash
openocd -f ~/openocd-cc26x2.cfg -c "adapter gpio" -c "shutdown" 2>&1
```

Confirm there are no syntax errors and `tck=17`, `tms=27`, `tdi=22`, `tdo=23` all report `chip 0`.

> **Why those 3 custom settings are in `~/openocd-cc26x2.cfg`:**
> 1. `runtest 50; sleep 30;`: Every CC26x2 chip powers off its JTAG domain during Standby sleep and boots in 2-pin cJTAG. Clocking `TCK` (`runtest 50`) and waiting `30 ms` lets the JTAG power domain wake up before switching to 4-wire JTAG.
> 2. `reset_config none`: Hardware `SRST` on CC26x2 powers off the ARM Debug Power Domain, causing `Debug regions are unpowered` during `reset halt`. Software `vectreset` resets the CPU while keeping debug alive.
> 3. `gdb-attach` hook: Automatically re-examines the JTAG/DAP chain when VS Code connects after a `GPIO 5` hardware reset.

### 4.4 Power Off, Connect Wires & Verify Live Hardware

1. Shut down the Pi 5 cleanly:
   ```bash
   sudo poweroff
   ```
   Wait ~10 seconds until the Pi 5 LED turns solid red, then **unplug the Pi 5 USB-C power cable**.
2. Connect the **10 wires** from **Section 3** between the Pi 5 header and the LaunchPad target side. Double-check `Pin 1 (3V3)` vs `Pin 2/4 (5V)`.
3. Plug USB-C back into the Pi 5, wait ~30 seconds, and SSH back in.
4. **Verify `UART0` (`/dev/ttyAMA0`):**
   ```bash
   ls -l /dev/ttyAMA*
   pinctrl get 14,15
   ```
   *(Note the comma with no spaces in `14,15`.)* You should see `/dev/ttyAMA0`, `GPIO14 = TXD0`, and `GPIO15 = RXD0`.
5. **Verify live 4-wire JTAG, Cortex-M4 halt, and flash probe:**
   ```bash
   openocd -f ~/openocd-cc26x2.cfg -c "init" -c "reset halt" -c "reg pc" -c "flash probe 0" -c "reset run" -c "shutdown" 2>&1
   ```
   Expected passing output includes:
   - `JTAG tap: cc26x2.jrc tap/device found: 0x3bb4102f (mfg: 0x017 (Texas Instruments), part: 0xbb41, ver: 0x3)`
   - `[cc26x2.cpu] Cortex-M4 r0p1 processor detected`
   - `target has 6 breakpoints, 4 watchpoints`
   - `xPSR: ... pc: ... msp: ...`
   - `flash 'cc26xx' found at 0x00000000`

### 4.5 Enable Always-On Services (`ser2net` + `openocd-cc26x2`)

Configure `/etc/ser2net.yaml` (matches [pi/ser2net.yaml](pi/ser2net.yaml)) for raw 8-bit TCP on port `4000`:

```bash
sudo cp /etc/ser2net.yaml /etc/ser2net.yaml.bak

sudo tee /etc/ser2net.yaml > /dev/null <<'EOF'
%YAML 1.1
---
connection: &cc26x2_uart
  accepter: tcp,4000
  enable: on
  options:
    kickolduser: true
  connector: serialdev,/dev/ttyAMA0,115200n81,local
EOF

sudo systemctl enable ser2net
sudo systemctl restart ser2net
```

Create and enable `/etc/systemd/system/openocd-cc26x2.service` (matches [pi/openocd-cc26x2.service](pi/openocd-cc26x2.service); replace `malinda` if you chose a different username):

```bash
sudo tee /etc/systemd/system/openocd-cc26x2.service > /dev/null <<'EOF'
[Unit]
Description=OpenOCD JTAG/GDB Server for TI CC26x2R1 (Pi 5 linuxgpiod)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=malinda
Group=gpio
ExecStart=/usr/bin/openocd -f /home/malinda/openocd-cc26x2.cfg
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now openocd-cc26x2
```

Verify both services are `active (running)` and all 4 TCP ports are listening:

```bash
systemctl status openocd-cc26x2 ser2net --no-pager | grep -E '●|Active:'
ss -tln | grep -E ':(3333|4000|4444|6666)\b'
hostname -I
```

You should see `0.0.0.0:3333`, `0.0.0.0:4444`, `0.0.0.0:6666`, and `*:4000`.

---

## 5. Windows PC One-Time Setup

Run all commands in **Section 5** in a **local Windows PowerShell** terminal on your PC.

### 5.1 Set Up Passwordless SSH

Confirm mDNS resolution works (`ping -4 malindapi.local`), then run these 3 lines **one by one** (Line 2 will prompt for your Pi password once):

```powershell
# 1. Generate Ed25519 SSH key if missing
if (!(Test-Path "$env:USERPROFILE\.ssh\id_ed25519")) { ssh-keygen -t ed25519 -N '""' -f "$env:USERPROFILE\.ssh\id_ed25519" }
```

```powershell
# 2. Copy public key to Pi 5 (enter your Pi SSH password when prompted)
Get-Content "$env:USERPROFILE\.ssh\id_ed25519.pub" | ssh malinda@malindapi.local "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

```powershell
# 3. Verify passwordless login (must print SSH_OK without asking for a password)
ssh malinda@malindapi.local "echo SSH_OK"
```

*(If `malindapi.local` does not resolve on your network, replace `malindapi.local` with the Pi's IPv4 address from `hostname -I`.)*

### 5.2 Install / Verify Arm GNU Toolchain (`arm-none-eabi-gdb`)

```powershell
where.exe arm-none-eabi-gdb
```

If not found, install it and open a new PowerShell window:

```powershell
winget install Arm.GnuArmEmbeddedToolchain
```

### 5.3 Configure VS Code (`Cortex-Debug`)

1. Install the **`Cortex-Debug`** extension (`marus25.cortex-debug`) in VS Code.
2. Press `Ctrl + ,` → search for **`cortex-debug.armToolchainPath`** → set it to your toolchain `bin` directory using **forward slashes** (JSON rejects unescaped backslashes):
   ```json
   "cortex-debug.armToolchainPath": "C:/Program Files (x86)/Arm GNU Toolchain arm-none-eabi/14.2 rel1/bin"
   ```
   *(Adjust the version folder if `where.exe arm-none-eabi-gdb` showed a different version than `14.2 rel1`.)*

### 5.4 Verify Network Reachability

```powershell
Test-NetConnection malindapi.local -Port 3333
Test-NetConnection malindapi.local -Port 4000
```

Both should return `TcpTestSucceeded : True`.

### 5.5 Recommended End-to-End Verification

1. **Test Flashing & Debugging:** Import TI SDK's **`empty`** (NoRTOS, TICLANG) example in CCS, build `Debug\empty.out`, flash with `windows\flash.cmd .\Debug\empty.out` (watch the LED blink), then copy [windows/launch.json.template](windows/launch.json.template) to `.vscode\launch.json`, set `"executable"` to `${workspaceFolder}/Debug/empty.out`, and press **F5** in VS Code to verify breakpoints and stepping.
2. **Test 115200 Binary UART:** Import and build TI SDK's **`uart2echo`** (NoRTOS, TICLANG) example, flash `Debug\uart2echo.out` with `windows\flash.cmd`, and run `python windows\uart_example.py`. You should see `EXACT BINARY MATCH: True` for `00 01 0a 0d 55 aa fe ff`.

### 5.6 (Optional): Direct Laptop ↔ Pi 5 Ethernet Cable (Recommended for Office / Lab)

Corporate or campus Wi-Fi networks often block mDNS (`.local`), use client isolation, or require captive portals. Using a standard Ethernet cable directly between your Windows laptop and the Pi 5 on a dedicated private `/24` subnet with **no default gateway** (`10.99.99.1` ↔ `10.99.99.2`):
- Works anywhere (even completely offline) and connects in `< 1 s`.
- Keeps your laptop's Wi-Fi internet connection undisturbed (no default gateway on Ethernet).
- Avoids Windows `169.254.x.x` link-local metric conflicts with virtual adapters such as VMware `VMnet1` / `VMnet8`.

1. **Check the Pi's existing `eth0` NetworkManager profile** (on Raspberry Pi OS Trixie this is `netplan-eth0`):
   ```powershell
   ssh malinda@malindapi.local "nmcli con show"
   ```

2. **Add the `eth0-direct` fallback profile on the Pi 5** (keeps normal router DHCP at priority `10` for 5 seconds, then falls back to `10.99.99.2/24` when plugged directly into a laptop):
   ```powershell
   ssh -t malinda@malindapi.local "sudo nmcli con modify netplan-eth0 ipv4.dhcp-timeout 5 ipv4.may-fail no connection.autoconnect-retries 1 connection.autoconnect-priority 10 && sudo nmcli con add type ethernet ifname eth0 con-name eth0-direct ipv4.method manual ipv4.addresses 10.99.99.2/24 ipv4.never-default yes connection.autoconnect yes connection.autoconnect-priority 0 && nmcli -f NAME,TYPE,AUTOCONNECT-PRIORITY,DEVICE con show"
   ```

3. **Set Windows `Ethernet` to `10.99.99.1 / 255.255.255.0` (leave Gateway and DNS blank):**
   - **Option A (Windows Settings GUI):** **Settings → Network & internet → Ethernet → IP assignment → Edit → Manual → IPv4 On** → IP address `10.99.99.1`, Subnet mask `255.255.255.0`, Gateway *(blank)*, DNS *(blank)* → **Save**.
   - **Option B (Administrator PowerShell):**
     ```powershell
     New-NetIPAddress -InterfaceAlias "Ethernet" -IPAddress 10.99.99.1 -PrefixLength 24
     ```
   *(If you later need your laptop's Ethernet port back on standard DHCP, switch IP assignment back to **Automatic (DHCP)** in Settings or run `Set-NetIPInterface -InterfaceAlias "Ethernet" -Dhcp Enabled` as Administrator.)*

4. **Plug the Ethernet cable directly between your laptop and the Pi 5 and verify:**
   ```powershell
   ssh malinda@10.99.99.2 "echo DIRECT_ETH_OK"
   Test-NetConnection 10.99.99.2 -Port 3333; Test-NetConnection 10.99.99.2 -Port 4000
   ```
   Type `yes` once to trust `10.99.99.2`'s host key, and confirm `DIRECT_ETH_OK` and `TcpTestSucceeded : True` on both ports.

---

## 6. Safe Shutdown & Persistence

Everything configured in this guide is saved persistently on the Pi's SD card and starts automatically on every boot. Before unplugging power from the Pi 5, always shut down cleanly from Windows:

```powershell
ssh malinda@malindapi.local "sudo poweroff"
```

Wait ~10 seconds until the Pi 5 LED turns solid red before removing USB-C power.
