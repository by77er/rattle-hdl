#!/usr/bin/env python3
"""fill.py TEMPLATE TRIAL_OUTPUT: replaces lines `@@ FUNCTION MODE` by what steps.py prints, to stdout."""
import pathlib,subprocess,sys
for l in open(sys.argv[1]):
    if l.startswith("@@"):
        _,*a=l.split(); sys.stdout.write(subprocess.run(["python3",str(pathlib.Path(__file__).with_name("steps.py")),sys.argv[2],*a],capture_output=True,text=True,check=True).stdout)
    else: sys.stdout.write(l)
