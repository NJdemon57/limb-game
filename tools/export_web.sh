#!/bin/sh
# Exports the web build and adds the page description used by the artifact host.
cd "$(dirname "$0")/.."
mkdir -p build/web
/opt/godot/godot --headless --path . --export-release "Web" build/web/index.html >/dev/null 2>&1 || exit 1
python3 - <<'PY'
p = "build/web/index.html"
s = open(p).read()
meta = '<meta name="claude:search" content="A playable 3D prototype of a co-op horror looting game where bodies lose limbs. Walk, hop on one leg, crawl or wriggle depending on which limbs are left, fight a hunched creature with fists, a stick or a bow, and watch bodies collapse as ragdolls. Blocky voxel-style characters in a dim grey test room.">'
if 'claude:search' not in s:
    s = s.replace("</title>", "</title>\n\t\t" + meta, 1)
# The artifact host doesn't serve .pck files: ship the pack as base64 inside a .js file
# and hand it to the engine as an ArrayBuffer instead of letting it fetch index.pck.
import base64, os
pck = open("build/web/index.pck", "rb").read()
open("build/web/index.pck.js", "w").write("window.GODOT_PCK_B64=\"" + base64.b64encode(pck).decode() + "\";\n")
os.remove("build/web/index.pck")
if "index.pck.js" not in s:
    s = s.replace('<script src="index.js"></script>', '<script src="index.js"></script>\n\t\t<script src="index.pck.js"></script>', 1)
    old = "engine.startGame({"
    assert old in s, "startGame call not found"
    new = ("(function (o) {\n"
           "\t\t\tconst bin = atob(window.GODOT_PCK_B64);\n"
           "\t\t\tconst buf = new Uint8Array(bin.length);\n"
           "\t\t\tfor (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);\n"
           "\t\t\to.args = ['--main-pack', 'index.pck'];\n"
           "\t\t\treturn Promise.all([engine.init('index'), engine.preloadFile(buf.buffer, 'index.pck')]).then(() => engine.start(o));\n"
           "\t\t})({")
    s = s.replace(old, new, 1)
open(p, "w").write(s)
PY
ls -la build/web | awk '{print $5, $9}'
