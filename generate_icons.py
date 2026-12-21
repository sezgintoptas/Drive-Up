import os
import sys
from PIL import Image
import json

dest_dir = "Assets.xcassets/AppIcon.appiconset"
src_image = sys.argv[1] if len(sys.argv) > 1 else os.path.join(dest_dir, "icon.png")

os.makedirs(dest_dir, exist_ok=True)
img = Image.open(src_image).convert("RGBA")

configurations = [
    {"size": 16, "scale": 1},
    {"size": 16, "scale": 2},
    {"size": 32, "scale": 1},
    {"size": 32, "scale": 2},
    {"size": 128, "scale": 1},
    {"size": 128, "scale": 2},
    {"size": 256, "scale": 1},
    {"size": 256, "scale": 2},
    {"size": 512, "scale": 1},
    {"size": 512, "scale": 2},
]

images_metadata = []

for conf in configurations:
    side = conf["size"] * conf["scale"]
    filename = f"mac-{conf['size']}x{conf['size']}@{conf['scale']}x.png"
    resized = img.resize((side, side), Image.Resampling.LANCZOS)
    resized.save(os.path.join(dest_dir, filename), "PNG")
    
    metadata = {
        "size": f"{conf['size']}x{conf['size']}",
        "idiom": "mac",
        "filename": filename,
        "scale": f"{conf['scale']}x"
    }
    images_metadata.append(metadata)

contents = {
    "images": images_metadata,
    "info": {
        "version": 1,
        "author": "xcode"
    }
}

with open(os.path.join(dest_dir, "Contents.json"), "w") as f:
    json.dump(contents, f, indent=2)

print("Icons generated successfully.")
