"""Raw 8-bit binary UART test against Raspberry Pi 5 ser2net (malindapi.local:4000)."""

import socket
import time

HOST = "malindapi.local"
PORT = 4000


def test_socket_binary_echo(host: str = HOST, port: int = PORT) -> None:
    """Verify 8-bit transparent binary TX/RX using Python's built-in socket module."""
    with socket.create_connection((host, port), timeout=2) as sock:
        time.sleep(0.2)
        try:
            banner = sock.recv(128)
            print("Initial bytes:", banner)
        except socket.timeout:
            pass

        # Includes 0x00, 0x0A (\n), 0x0D (\r), and 0xFF to verify zero translation/escaping
        tx = bytes([0x00, 0x01, 0x0A, 0x0D, 0x55, 0xAA, 0xFE, 0xFF])
        sock.sendall(tx)
        time.sleep(0.2)
        rx = sock.recv(64)

        print("TX:", tx.hex(" "))
        print("RX:", rx.hex(" "))
        print("EXACT BINARY MATCH:", tx == rx)


def example_pyserial(host: str = HOST, port: int = PORT) -> None:
    """Drop-in replacement for serial.Serial('COMx', 115200) using pyserial."""
    import serial  # pip install pyserial

    with serial.serial_for_url(f"socket://{host}:{port}", timeout=2) as ser:
        tx = bytes([0x00, 0x01, 0x0A, 0x0D, 0x55, 0xAA, 0xFE, 0xFF])
        ser.write(tx)
        rx = ser.read(len(tx))
        print("pyserial TX:", tx.hex(" "))
        print("pyserial RX:", rx.hex(" "))
        print("EXACT BINARY MATCH:", tx == rx)


if __name__ == "__main__":
    test_socket_binary_echo()
    # example_pyserial()
