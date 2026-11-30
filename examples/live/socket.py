#!/usr/bin/env python3
"""Gửi Live Activity thẳng qua socket của Roost, không cần lệnh `roost`.
Mỗi kết nối một dòng JSON. Giao thức đầy đủ: docs/LIVE-ACTIVITY.md.
    python3 examples/live/socket.py
"""
import json, os, socket, time

SOCK = os.path.expanduser("~/Library/Application Support/Roost/claude.sock")

def live(action, **fields):
    msg = {"notch_event": "Live", "action": action, **fields}
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(2)
        s.connect(SOCK)
        s.sendall((json.dumps(msg) + "\n").encode())

live("start", id="py-upload", title="Tải ảnh lên", icon="icloud.and.arrow.up.fill", progress=0, state="0 / 40 ảnh")
for n in range(0, 41, 8):
    time.sleep(1)
    live("update", id="py-upload", progress=n * 100 / 40, state=f"{n} / 40 ảnh")
live("end", id="py-upload", state="Đã tải 40 ảnh")
