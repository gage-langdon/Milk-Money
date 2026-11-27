"""Run tests/test.lua with a Lua 5.1 interpreter, or with a lua51.dll named by LUA51_DLL."""

import ctypes
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def with_dll(path):
    lua = ctypes.CDLL(path)
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.lua_tolstring.restype = ctypes.c_char_p
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.luaL_loadstring.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
    state = lua.luaL_newstate()
    lua.luaL_openlibs(state)
    code = b"return dofile('tests/test.lua')"
    if lua.luaL_loadstring(state, code) or lua.lua_pcall(state, 0, 0, 0):
        print(lua.lua_tolstring(state, -1, None).decode("utf8", "replace"))
        return 1
    return 0


def main():
    os.chdir(ROOT)
    sys.stdout.flush()
    for name in ("lua5.1", "luajit", "lua"):
        exe = shutil.which(name)
        if exe:
            return subprocess.call([exe, "tests/test.lua"])
    dll = os.environ.get("LUA51_DLL")
    if dll:
        return with_dll(dll)
    print("No Lua 5.1 found. Install one, or set LUA51_DLL to a lua51 library.")
    return 2


sys.exit(main())
