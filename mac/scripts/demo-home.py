#!/usr/bin/env python3
"""Build the skill's fake home and stand-in command-line tools, for trying the app without touching real data.

  python3 mac/scripts/demo-home.py DIR

Writes DIR/home (the fake home) and DIR/bin (stand-ins for gh, aws, npm and others that answer from a script).
Start the app or a script with ACCESS_LENS_HOME=DIR/home and DIR/bin first on PATH. Keep real tools off that PATH:
a tool with no stand-in, such as gcloud, would otherwise run for real.
"""
import os, sys
from pathlib import Path

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, "..", "..", "access-lens", "scripts"))
sys.dont_write_bytecode = True
import selftest  # noqa: E402


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    root = Path(sys.argv[1]).resolve()
    home, bindir = root / "home", root / "bin"
    home.mkdir(parents=True, exist_ok=True)
    bindir.mkdir(parents=True, exist_ok=True)
    selftest.stand_ins(bindir, selftest.fake_home(home))
    print("Fake home: %s\nStand-in tools: %s" % (home, bindir))


if __name__ == "__main__":
    main()
