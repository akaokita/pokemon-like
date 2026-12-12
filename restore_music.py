# Restore music/*.ogg from the text copies in music-src/.
# Run once after cloning:  python restore_music.py
import base64
import os

root = os.path.dirname(os.path.abspath(__file__))
src = os.path.join(root, "music-src")
out = os.path.join(root, "music")
os.makedirs(out, exist_ok=True)

names = [
    "battle1.ogg",
    "battle2.ogg",
    "battle3.ogg",
    "battle4.ogg",
    "battle5.ogg",
    "poker.ogg",
    "poker1.ogg",
    "poker2.ogg",
    "poker3.ogg",
    "tavern.ogg",
    "wild.ogg",
]

for name in names:
    direct = os.path.join(src, name + ".b64")
    if os.path.exists(direct):
        text = open(direct, "r", encoding="ascii").read()
    else:
        parts = []
        i = 0
        while True:
            part = os.path.join(src, "%s.b64.part%02d" % (name, i))
            if not os.path.exists(part):
                break
            parts.append(open(part, "r", encoding="ascii").read())
            i += 1
        if not parts:
            raise SystemExit("missing music source for " + name)
        text = "".join(parts)
    data = base64.b64decode(text)
    path = os.path.join(out, name)
    with open(path, "wb") as f:
        f.write(data)
    print("wrote", path, len(data))
