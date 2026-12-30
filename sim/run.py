"""Invoke a compiler in the caller's external build directory."""
from pathlib import Path
import subprocess,sys
root=Path(__file__).resolve().parents[1]
if Path.cwd().is_relative_to(root): raise SystemExit("Run outside source tree")
mode=sys.argv[1]
if mode not in ('quickstart','passive','selftest'): raise SystemExit("Unknown file list")
args=[]
for line in (root/'sim'/(mode+'.f')).read_text().splitlines():
    prefix='+incdir+' if line.startswith('+incdir+') else ''
    args.append(prefix+str(root/line.removeprefix(prefix)))
if not sys.argv[2:]: raise SystemExit("Specify compiler and UVM options")
sys.exit(subprocess.call(sys.argv[2:]+args))
