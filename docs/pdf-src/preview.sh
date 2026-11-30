#!/usr/bin/env bash
# render PDF pages to PNG contact sheets for visual review
set -e; cd "$(dirname "$0")"; rm -rf preview; mkdir -p preview
pdftoppm -r 50 -png ../Kujang-IEC61850-Specification.pdf preview/p
python3 - <<'PY'
from PIL import Image; import glob
fs=sorted(glob.glob('preview/p-*.png'))
for k in range(0,len(fs),12):
    ims=[Image.open(f) for f in fs[k:k+12]]; w,h=ims[0].size
    sheet=Image.new('RGB',(w*6,h*2),'white')
    for i,im in enumerate(ims): sheet.paste(im,((i%6)*w,(i//6)*h))
    sheet.save(f'preview/sheet-{k//12}.png')
PY
