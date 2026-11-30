#!/usr/bin/env python3
"""Kept for old references: the checker now lives in tools/check_contrast.py (light + dark)."""
import pathlib, subprocess, sys
tool = pathlib.Path(__file__).resolve().parent.parent / "tools" / "check_contrast.py"
sys.exit(subprocess.call([sys.executable, str(tool), *sys.argv[1:]]))
