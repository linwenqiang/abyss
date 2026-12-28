"""Wait for other private runs without opening a window or touching their processes."""
import subprocess
import time


def wait_idle():
    while True:
        listing = subprocess.check_output(
            ['tasklist.exe', '/FO', 'CSV', '/NH'], creationflags=subprocess.CREATE_NO_WINDOW)
        names = [line.split(b'",', 1)[0].lower() for line in listing.splitlines()]
        if not any(b'game_x64h' in n or b'y3' in n for n in names):
            return
        time.sleep(4)
