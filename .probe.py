import os, sys
with open('/tmp/pa-502/e3d97b90-13fa-43e5-b723-82a507b1223a/probe.log', 'a') as f:
    f.write(f"cwd={os.getcwd()}\nargv={sys.argv[1:]}\n")
