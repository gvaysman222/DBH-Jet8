"""Offline only. Run from Mod with Python 3 + lupa. No DBH or Steam."""
from pathlib import Path
import os
from lupa.lua54 import LuaRuntime
os.chdir(Path(__file__).resolve().parents[1])
lua=LuaRuntime()
for f in Path("Scripts").glob('*.lua'):
    lua.compile(f.read_text(encoding='utf-8'), name=f.name)
lua.execute('package.path="Scripts/?.lua;"..package.path')
lua.execute(Path('checks/coop.lua').read_text(encoding='utf-8'))
