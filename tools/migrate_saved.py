"""Copies Richy Rich's saved data to Milk Money, once, after the rename. Run with WoW closed.

    python tools/migrate_saved.py "C:/Program Files (x86)/World of Warcraft/_forever_"

For every account and character it copies SavedVariables/RichyRich.lua to MilkMoney.lua, renaming the saved
variables inside. The old files are left as they are. An existing MilkMoney.lua is never overwritten.
"""
import re
import subprocess
import sys
from pathlib import Path

NAMES = {"RichyRichDB": "MilkMoneyDB", "RichyRichHistory": "MilkMoneyHistory", "RichyRichCharDB": "MilkMoneyCharDB"}


def wow_running():
    out = subprocess.run(["tasklist"], capture_output=True, text=True).stdout.lower()
    return "wow.exe" in out


def main(game):
    if wow_running():
        print("WoW is running. Quit it first, or it will write the old files again.")
        return 1
    accounts = Path(game) / "WTF" / "Account"
    done = 0
    for old in accounts.rglob("SavedVariables/RichyRich.lua"):
        new = old.with_name("MilkMoney.lua")
        if new.exists():
            print("skipped, already there:", new)
            continue
        text = old.read_text(encoding="utf8")
        for a, b in NAMES.items():
            text = re.sub(r"(?m)^%s = " % a, b + " = ", text)
        new.write_text(text, encoding="utf8")
        print("copied:", new)
        done += 1
    print(done, "files copied")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else r"C:\Program Files (x86)\World of Warcraft\_forever_"))
