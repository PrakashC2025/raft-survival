#!/usr/bin/env python3
import os
import shutil
import subprocess
import sys

def main():
    target_repo = sys.argv[1] if len(sys.argv) > 1 else "."
    src_scripts = os.path.join(os.path.dirname(os.path.abspath(__file__)), "scripts")
    dst_scripts = os.path.join(target_repo, "scripts")
    if not os.path.isdir(dst_scripts):
        print(f"Error: '{dst_scripts}' not found. Run this script from your raft-survival repo root.")
        sys.exit(1)

    # First restore all scripts from Git so any previously extracted files are clean
    try:
        subprocess.run(["git", "-C", target_repo, "checkout", "--", "scripts/"], check=True)
        print("Restored clean scripts/ directory from local Git history.")
    except Exception:
        pass

    for fname in os.listdir(src_scripts):
        if fname.endswith(".gd"):
            shutil.copy2(os.path.join(src_scripts, fname), os.path.join(dst_scripts, fname))
            print(f"Applied verified {fname}")

    print("\nDone! Reload your project in Godot 4.7 and press F5.")

if __name__ == "__main__":
    main()
