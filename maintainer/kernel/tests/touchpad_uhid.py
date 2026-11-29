#!/usr/bin/env python3
"""BUGS 233: emulate the Xiaomi keyboard cover's touchpad ("Xiaomi Touch") on the tablet, no cover needed.

Reads HID_TouchReportDescriptor from the kernel's nanosic_driver_v2/nano_input.h and writes a script for Android's
`hid` tool (uhid): register the same descriptor + 15d9:00a1, then a one-finger swipe, a two-finger scroll and a click.
  touchpad_uhid.py <nano_input.h> [--fix] > tp.jsonl      (--fix: unit exponent 0x0D -> 0x0E, the BUGS 233 fix)
  adb push tp.jsonl /data/local/tmp/ ; adb shell su -c 'hid /data/local/tmp/tp.jsonl'
Check: `dumpsys input` RecentQueue (deviceId of Xiaomi Touch). Broken: HOVER_MOVE with the cursor not moving, no
TWO_FINGER_SWIPE; fixed: cursor moves, scroll = classification TWO_FINGER_SWIPE. The device goes away when hid exits.
"""
import json
import re
import sys

src = open(sys.argv[1]).read()
defs = {m.group(1): int(m.group(2)) for m in re.finditer(r'#define\s+(\w+)\s+(\d+)\b', src)}
body = re.sub(r'//[^\n]*', '', re.search(r'HID_TouchReportDescriptor\[\]\s*=\s*\{(.*?)\};', src, re.S).group(1))
desc = []
for tok in body.split(','):
    t = tok.strip()
    if t:
        for k, v in defs.items():
            t = re.sub(r'\b%s\b' % k, str(v), t)
        desc.append(eval(t, {}) & 0xff)
if '--fix' in sys.argv:
    for i in range(len(desc) - 1):
        if desc[i] == 0x55 and desc[i + 1] == 0x0d:
            desc[i + 1] = 0x0e
ev = [{"id": 1, "command": "register", "name": "Xiaomi Touch", "vid": 0x15d9, "pid": 0x00a1, "bus": "usb",
       "descriptor": desc, "feature_reports": [{"id": 25, "data": [25, 3]}]},
      {"id": 1, "command": "delay", "duration": 9000}]


def add(btn, fingers, d=10):
    # report 25: buttons, 3 x (tip|inrange|valid, contact id, x16, y16), contact count
    r = [0x19, btn]
    for i in range(3):
        if i < len(fingers):
            fid, x, y, down = fingers[i]
            r += [0x07 if down else 0x02, fid, x & 255, x >> 8, y & 255, y >> 8]
        else:
            r += [0] * 6
    ev.append({"id": 1, "command": "report", "report": r + [len(fingers)]})
    ev.append({"id": 1, "command": "delay", "duration": d})


for k in range(60):
    add(0, [(1, 800 + 20 * k, 900, True)])
add(0, [(1, 2000, 900, False)]); add(0, [], 300)
for k in range(40):
    add(0, [(1, 1200, 600 + 15 * k, True), (2, 1700, 600 + 15 * k, True)])
add(0, [(1, 1200, 1200, False), (2, 1700, 1200, False)]); add(0, [], 300)
add(0, [(1, 1400, 1000, True)], 50); add(1, [(1, 1400, 1000, True)], 80); add(0, [(1, 1400, 1000, True)], 50)
add(0, [(1, 1400, 1000, False)]); add(0, [], 3000)
for e in ev:
    print(json.dumps(e))
