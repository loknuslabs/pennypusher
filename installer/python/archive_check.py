import json, os, shutil, sys, tarfile
source, target = sys.argv[1:]
names = set()
with tarfile.open(source, 'r:gz') as tar:
    for member in tar:
        names.add(member.name)
        if member.isfile():
            stream = tar.extractfile(member)
            if member.name in ('manifest.json', 'data.json'): json.load(stream)
            else:
                while stream.read(1 << 20): pass
assert {'manifest.json', 'data.json'} <= names, names
os.makedirs(os.path.dirname(target), mode=0o700, exist_ok=True)
shutil.move(source, target)
