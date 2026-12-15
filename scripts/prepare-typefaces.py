#!/usr/bin/env python3
"""Prepare local OFL font sources. See packages/design-tokens/fonts/README.md."""
import hashlib
from pathlib import Path
import shutil
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

root = Path(__file__).resolve().parents[1]
fonts = root / 'packages/design-tokens/fonts'
inputs = Path(sys.argv[1])
for name, digest in [
    ('Inter.ttf', '29160a80ff49ddcab2c97711247e08b1fab27a484a329ce8b813d820dc559031'),
    ('SerifVF.ttf', '050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9'),
]:
    path = inputs / name
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f'Unexpected source: {name}')
    font = TTFont(path, recalcTimestamp=False)
    is_ui = name == 'Inter.ttf'
    if is_ui:
        options = subset.Options()
        options.layout_features = ['*']
        options.name_IDs = ['*']
        options.name_languages = ['*']
        worker = subset.Subsetter(options=options)
        worker.populate(unicodes=set(range(32, 256)) | {0x2009, 0x2013, 0x2014, 0x2212, 0x20ac})
        worker.subset(font)
    instantiateVariableFont(font, {'opsz': 14} if is_ui else {'wght': 500}, inplace=True)
    family, style = ('AskXuan Inter', 'Regular') if is_ui else ('AskXuan Serif', 'Medium')
    postscript = family.replace(' ', '') + '-' + style
    names = {1: family, 2: style, 3: postscript, 4: family + ' ' + style, 6: postscript,
             16: family, 17: style, 21: family, 22: style, 25: family.replace(' ', '')}
    for record in font['name'].names:
        if record.nameID in names:
            record.string = names[record.nameID].encode(record.getEncoding())
    if is_ui:
        output = fonts / 'inter'
        output.mkdir(exist_ok=True)
        font.flavor = 'woff2'
        font.save(output / 'AskXuanInter.woff2')
        (output / 'OFL.txt').write_text('\n'.join(line.rstrip() for line in (inputs / 'Inter-OFL.txt').read_text().splitlines()) + '\n')
        h5 = root / 'apps/web-h5/src/theme/fonts'
        if h5.is_dir():
            shutil.copytree(output, h5 / 'inter', dirs_exist_ok=True)
    else:
        font.save(fonts / 'AskXuanSerif-Medium.ttf')
