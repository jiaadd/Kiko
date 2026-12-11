#!/usr/bin/env python3
"""Build only bundled feedback resources. Never downloads executable web content."""
import hashlib
import json
from pathlib import Path
import zipfile

root = Path(__file__).resolve().parent.parent
source = root / 'SupportWeb'
target = root / 'Kiko' / 'Resources'
names = ['index.html', 'style.css', 'feedback.js']
manifest = {name: hashlib.sha256((source / name).read_bytes()).hexdigest() for name in names}
with zipfile.ZipFile(target / 'EntrySupport.zip', 'w', compression=zipfile.ZIP_STORED) as archive:
    for name in names:
        item = zipfile.ZipInfo(name, (2026, 12, 10, 0, 0, 0))
        item.compress_type = zipfile.ZIP_STORED
        archive.writestr(item, (source / name).read_bytes())
(target / 'EntrySupportManifest.json').write_text(json.dumps(manifest, sort_keys=True, separators=(',', ':')) + '\n')
print('Bundled feedback ZIP and SHA-256 manifest generated.')
