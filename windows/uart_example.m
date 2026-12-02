% Raw 8-bit binary UART client for Raspberry Pi 5 ser2net (malindapi.local:4000)
% Replaces serialport("COMx", 115200) with a transparent TCP socket stream.

t = tcpclient("malindapi.local", 4000, "Timeout", 5);

% Drain any stale boot bytes if present
if t.NumBytesAvailable > 0
    flush(t);
end

% Send raw binary bytes (includes 0x00, 0x0A, 0x0D, 0xFF) to MCU DIO2 (RX)
tx = uint8([0x00, 0x01, 0x0A, 0x0D, 0x55, 0xAA, 0xFE, 0xFF]);
write(t, tx, "uint8");

pause(0.2);

if t.NumBytesAvailable > 0
    rx = read(t, t.NumBytesAvailable, "uint8");
    fprintf("TX: %s\n", sprintf("%02x ", tx));
    fprintf("RX: %s\n", sprintf("%02x ", rx));
    fprintf("EXACT BINARY MATCH: %d\n", isequal(tx, rx));
else
    disp("No bytes received (verify uart2echo or UART firmware is running).");
end

clear t
