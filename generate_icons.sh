#!/bin/bash
SRC_ICON="$1"
DEST_DIR="Assets.xcassets/AppIcon.appiconset"

mkdir -p "$DEST_DIR"

sips -z 16 16     "$SRC_ICON" --out "$DEST_DIR/mac-16x16@1x.png"
sips -z 32 32     "$SRC_ICON" --out "$DEST_DIR/mac-16x16@2x.png"
sips -z 32 32     "$SRC_ICON" --out "$DEST_DIR/mac-32x32@1x.png"
sips -z 64 64     "$SRC_ICON" --out "$DEST_DIR/mac-32x32@2x.png"
sips -z 128 128   "$SRC_ICON" --out "$DEST_DIR/mac-128x128@1x.png"
sips -z 256 256   "$SRC_ICON" --out "$DEST_DIR/mac-128x128@2x.png"
sips -z 256 256   "$SRC_ICON" --out "$DEST_DIR/mac-256x256@1x.png"
sips -z 512 512   "$SRC_ICON" --out "$DEST_DIR/mac-256x256@2x.png"
sips -z 512 512   "$SRC_ICON" --out "$DEST_DIR/mac-512x512@1x.png"
sips -z 1024 1024 "$SRC_ICON" --out "$DEST_DIR/mac-512x512@2x.png"

cat << 'JSON' > "$DEST_DIR/Contents.json"
{
  "images" : [
    {
      "size" : "16x16",
      "idiom" : "mac",
      "filename" : "mac-16x16@1x.png",
      "scale" : "1x"
    },
    {
      "size" : "16x16",
      "idiom" : "mac",
      "filename" : "mac-16x16@2x.png",
      "scale" : "2x"
    },
    {
      "size" : "32x32",
      "idiom" : "mac",
      "filename" : "mac-32x32@1x.png",
      "scale" : "1x"
    },
    {
      "size" : "32x32",
      "idiom" : "mac",
      "filename" : "mac-32x32@2x.png",
      "scale" : "2x"
    },
    {
      "size" : "128x128",
      "idiom" : "mac",
      "filename" : "mac-128x128@1x.png",
      "scale" : "1x"
    },
    {
      "size" : "128x128",
      "idiom" : "mac",
      "filename" : "mac-128x128@2x.png",
      "scale" : "2x"
    },
    {
      "size" : "256x256",
      "idiom" : "mac",
      "filename" : "mac-256x256@1x.png",
      "scale" : "1x"
    },
    {
      "size" : "256x256",
      "idiom" : "mac",
      "filename" : "mac-256x256@2x.png",
      "scale" : "2x"
    },
    {
      "size" : "512x512",
      "idiom" : "mac",
      "filename" : "mac-512x512@1x.png",
      "scale" : "1x"
    },
    {
      "size" : "512x512",
      "idiom" : "mac",
      "filename" : "mac-512x512@2x.png",
      "scale" : "2x"
    }
  ],
  "info" : {
    "version" : 1,
    "author" : "xcode"
  }
}
JSON
