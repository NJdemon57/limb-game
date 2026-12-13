#!/bin/sh
# Exports the sewer map's web build and adds the page description used by the artifact host.
cd "$(dirname "$0")/.."
mkdir -p build/web_sewer
/opt/godot/godot --headless --path . --export-release "Web Sewer" build/web_sewer/index.html >/dev/null 2>&1 || exit 1
python3 - <<'PY'
p = "build/web_sewer/index.html"
s = open(p).read()
meta = '<meta name="claude:search" content="An explorable 3D atmosphere test: climb down an open manhole from a dark back alley into brick sewer tunnels with a dirty water channel, then find a hidden underground facility with abandoned, flickering labs. Walk with a camera and a flashlight.">'
if 'claude:search' not in s:
    s = s.replace("</title>", "</title>\n\t\t" + meta, 1)
# The artifact host doesn't serve .pck files: ship the pack as base64 inside a .js file
# and hand it to the engine as an ArrayBuffer instead of letting it fetch index.pck.
import base64, os
pck = open("build/web_sewer/index.pck", "rb").read()
open("build/web_sewer/index.pck.js", "w").write("window.GODOT_PCK_B64=\"" + base64.b64encode(pck).decode() + "\";\n")
os.remove("build/web_sewer/index.pck")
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
ls -la build/web_sewer | awk '{print $5, $9}'
