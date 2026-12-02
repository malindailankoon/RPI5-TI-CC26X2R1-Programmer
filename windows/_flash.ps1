param(
    [Parameter(Mandatory = $true)]
    [string]$Firmware,
    [string]$PiHost = "malinda@malindapi.local",
    [switch]$NoHardReset
)

$ErrorActionPreference = "Stop"
if (!(Test-Path $Firmware)) {
    throw "File not found: $Firmware"
}

$ext = [System.IO.Path]::GetExtension($Firmware).ToLower()
$remoteFile = "/tmp/cc26x2_fw$ext"

Write-Host "Uploading $Firmware -> ${PiHost}:${remoteFile} ..." -ForegroundColor Cyan
scp -q "$Firmware" "${PiHost}:${remoteFile}"
if ($LASTEXITCODE -ne 0) {
    throw "SCP upload failed!"
}

Write-Host "Flashing, verifying, and resetting CC26x2R1 ..." -ForegroundColor Cyan
$pyCmd = @"
import socket, sys
s = socket.create_connection(('127.0.0.1', 6666), timeout=60)
cmd = 'capture {jtag arp_init; cc26x2.cpu arp_examine; program $remoteFile verify reset}\x1a'
s.sendall(cmd.encode())
chunks = []
while True:
    b = s.recv(4096)
    if not b:
        break
    chunks.append(b)
    if b'\x1a' in b:
        break
s.close()
out = b''.join(chunks).split(b'\x1a', 1)[0].decode(errors='replace')
print(out)
sys.exit(0 if 'Verified OK' in out else 1)
"@

$pyCmd | ssh $PiHost "python3 -"
if ($LASTEXITCODE -ne 0) {
    throw "Flash failed!"
}

if (-not $NoHardReset) {
    Write-Host "Pulsing hardware RST via Pi GPIO 5 ..." -ForegroundColor Cyan
    ssh $PiHost "pinctrl set 5 op dl && sleep 0.05 && pinctrl set 5 ip pu"
    if ($LASTEXITCODE -ne 0) {
        throw "Hardware RST pulse failed!"
    }
}

Write-Host "Done!" -ForegroundColor Green
