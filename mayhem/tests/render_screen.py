#!/usr/bin/env python3
"""Render a captured terminal byte stream (ttyplot's stdout) into the final screen text.

usage: render_screen.py COLUMNS LINES < capture > screen.txt
"""
import sys

import pyte

cols, lines = int(sys.argv[1]), int(sys.argv[2])
screen = pyte.Screen(cols, lines)
pyte.ByteStream(screen).feed(sys.stdin.buffer.read())
sys.stdout.write(''.join(line.rstrip() + '\n' for line in screen.display))
