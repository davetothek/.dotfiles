#!/usr/bin/python3 -IS

# SPDX-License-Identifier: MIT
# Copyright David Kristiansen

"""haptic.py — play one haptic pulse on a Logitech MX Master 4.

Usage: haptic.py <event or waveform>
       haptic.py watch

The waybar module in haptic.c starts this script with the event "hover" or
"click". The EVENTS table sets the waveform of each event. Give the name of a
waveform to feel that waveform.

The watch command runs until sway stops. It plays "workspace" when the focus
moves to a different workspace. The user unit haptic.service starts it.

The pulse is optional. The script exits with status 0 and no output when the
mouse is not connected, does not answer, or refuses access. Access to the
hidraw node comes from the udev rule of the OpenLogi package.

The script finds a mouse that is connected through Bluetooth. A Logi Bolt
receiver uses a different product ID and device index.
"""

import glob
import json
import os
import select
import subprocess
import sys
import time

# Bus 0005 is Bluetooth. 046D:B042 is the MX Master 4.
HID_ID = "HID_ID=0005:0000046D:0000B042"

# HID++ 2.0 long report: ID, device index, feature index, function and
# software ID, then the parameters. The kernel needs all 20 bytes.
LONG_REPORT = 0x11
REPORT_SIZE = 20
DEVICE_INDEX = 0xFF
# The software ID separates these replies from the replies to openlogi-agent.
SOFTWARE_ID = 0x0A

ROOT_INDEX = 0x00
GET_FEATURE = 0
HAPTIC_FEATURE = (0x19, 0xB0)
PLAY_WAVEFORM = 4

WAVEFORMS = {
    "sharp": 0x00,
    "damp": 0x01,
    "collision": 0x02,
    "subtle": 0x04,
}

# A mouse that sleeps needs about 0.3 s to answer. A click can wait for that.
# The other events do not wait, because a late pulse feels wrong, and a mouse
# that sleeps is not in the hand of the user.
CLICK_TIMEOUT = 0.5
QUICK_TIMEOUT = 0.1

EVENTS = {
    "hover": ("subtle", QUICK_TIMEOUT),
    "click": ("sharp", CLICK_TIMEOUT),
    "workspace": ("collision", QUICK_TIMEOUT),
}


def find_mouse():
    """Return the hidraw node of the mouse, or None."""
    for uevent in glob.glob("/sys/class/hidraw/hidraw*/device/uevent"):
        try:
            with open(uevent, encoding="utf-8") as f:
                if HID_ID in f.read().splitlines():
                    return "/dev/" + uevent.split("/")[4]
        except OSError:
            continue
    return None


def send(fd, feature_index, function, *params):
    """Send one request and return its header, which the reply repeats."""
    header = bytes([feature_index, function << 4 | SOFTWARE_ID])
    report = bytes([LONG_REPORT, DEVICE_INDEX]) + header + bytes(params)
    os.write(fd, report.ljust(REPORT_SIZE, b"\0"))
    return header


def haptic_index(fd, timeout):
    """Return the index of the haptic feature, or 0 if there is none.

    The firmware assigns the index, so a firmware update can move it.
    """
    header = send(fd, ROOT_INDEX, GET_FEATURE, *HAPTIC_FEATURE)
    deadline = time.monotonic() + timeout
    while (left := deadline - time.monotonic()) > 0:
        if not select.select([fd], [], [], left)[0]:
            break
        reply = os.read(fd, 64)
        if reply[0] == LONG_REPORT and reply[2:4] == header:
            return reply[4]
    return 0


def play(waveform, timeout):
    """Play one waveform. Do nothing when the mouse is not available."""
    node = find_mouse()
    if node is None:
        return
    try:
        fd = os.open(node, os.O_RDWR | os.O_NONBLOCK | os.O_CLOEXEC)
        try:
            index = haptic_index(fd, timeout)
            if index:
                send(fd, index, PLAY_WAVEFORM, WAVEFORMS[waveform])
        finally:
            os.close(fd)
    except OSError:
        # The mouse can disconnect at any time, and access can be denied.
        pass


def watch():
    """Play a pulse for each change of the focused workspace."""
    command = ["swaymsg", "-r", "-m", "-t", "subscribe", '["workspace"]']
    with subprocess.Popen(command, stdout=subprocess.PIPE) as sway:
        for line in sway.stdout:
            if json.loads(line).get("change") == "focus":
                play(*EVENTS["workspace"])


def main():
    name = sys.argv[1] if len(sys.argv) == 2 else ""
    if name == "watch":
        watch()
        return 0

    waveform, timeout = EVENTS.get(name, (name, CLICK_TIMEOUT))
    if waveform not in WAVEFORMS:
        names = ", ".join(["watch", *EVENTS, *WAVEFORMS])
        print(f"Usage: haptic.py <name>\nUse one of: {names}", file=sys.stderr)
        return 2
    play(waveform, timeout)
    return 0


if __name__ == "__main__":
    sys.exit(main())
