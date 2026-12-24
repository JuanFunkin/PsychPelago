"""Packs apworld/fnf_psychpelago into fnf_psychpelago.apworld."""
import json
import pathlib
import zipfile

root = pathlib.Path(__file__).parent
source = root / "fnf_psychpelago"
target = root / "fnf_psychpelago.apworld"
with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as apworld:
    for path in sorted(source.rglob("*")):
        if path.is_file() and "__pycache__" not in path.parts and path.name != "archipelago.json":
            apworld.write(path, path.relative_to(root).as_posix())
    manifest = json.loads((source / "archipelago.json").read_text())
    manifest.update(version=7, compatible_version=7)
    apworld.writestr("fnf_psychpelago/archipelago.json", json.dumps(manifest))
print(target)
