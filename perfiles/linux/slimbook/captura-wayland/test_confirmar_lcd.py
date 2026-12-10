import os
from pathlib import Path
import tempfile
import unittest

from confirmar_lcd import command, execute


_FAKE = '''#!/usr/bin/python3
import socket, sys
args = sys.argv[1:]
assert args[:-1] == ["--lcd-real","--salida","eDP-1","--segundos","1",
                    "--espera","8","--ritmo","feedback","--lcd-fd"]
with socket.socket(fileno=int(args[-1])) as channel:
    sys.stderr.write("LCD_LISTA " + ("0"*32 if sys.argv[0].endswith("good") else "oops") + "\\n")
    sys.stderr.flush()
    seen = channel.recv(128)
    channel.settimeout(0.06)
    try:
        extra = channel.recv(128)
    except TimeoutError:
        extra = b""
    sys.stdout.buffer.write(seen+extra)
'''


class ConfirmationTest(unittest.TestCase):
    def attempt(self, answer, *, valid_nonce=True, wait_ack=0.25):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            fake = root / ("good" if valid_nonce else "bad")
            fake.write_text(_FAKE)
            fake.chmod(0o700)
            rfd, wfd = os.pipe()
            try:
                if answer is not None:
                    os.write(wfd, answer)
                    os.close(wfd)
                    wfd = None
                with (root / "out").open("xb") as out, (root / "err").open("xb") as err:
                    rc = execute(fake, rfd, out, err, wait_ack=wait_ack)
                return rc, (root / "out").read_bytes()
            finally:
                os.close(rfd)
                if wfd is not None:
                    os.close(wfd)

    def test_explicit_ack_exactly_one_packet(self):
        self.assertEqual(self.attempt(b"LCD\nLCD\n"), (0, b"LCD-OK!" + b"0"*32))

    def test_timeout_without_ack(self):
        self.assertEqual(self.attempt(None), (2, b""))

    def test_eof_without_ack(self):
        self.assertEqual(self.attempt(b""), (2, b""))

    def test_invalid_input_without_ack(self):
        for text in (b"NO\n", b"lcd\n", b"LCD \n"):
            with self.subTest(text=text):
                self.assertEqual(self.attempt(text), (2, b""))

    def test_bad_nonce_without_ack(self):
        self.assertEqual(self.attempt(b"LCD\n", valid_nonce=False), (2, b""))

    def test_real_parameters_are_fixed(self):
        self.assertEqual(command("fixture", 7), [
            "fixture", "--lcd-real", "--salida", "eDP-1", "--segundos", "1",
            "--espera", "8", "--ritmo", "feedback", "--lcd-fd", "7",
        ])


if __name__ == "__main__":
    unittest.main()
