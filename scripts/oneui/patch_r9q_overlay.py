#!/usr/bin/env python3
# product/overlay/framework-res__r9qxxx__auto_generated_rro_product.apk: status_bar_height_portrait 6.138mm -> 99px.
# Satuan mm memakai DPI fisik panel; vayu melaporkan DPI ~10x -> status bar 947px. Lalu zipalign + apksigner (v3).
import zipfile,sys
src,dst=sys.argv[1],sys.argv[2]
z=zipfile.ZipFile(src); o=zipfile.ZipFile(dst,'w')
for i in z.infolist():
    if i.filename.startswith('META-INF/'): continue
    d=z.read(i.filename)
    if i.filename=='resources.arsc':
        if d.count(bytes.fromhex('25a91103'))!=1: sys.exit("overlay beda versi")
        o.writestr(i.filename,d.replace(bytes.fromhex('25a91103'),(99<<8).to_bytes(4,'little')),compress_type=zipfile.ZIP_STORED)
    else: o.writestr(i.filename,d,compress_type=zipfile.ZIP_DEFLATED)
o.close()
