#!/bin/bash
# Validate two Release builds (hardware, simulator) before copying any artifact.
set -euo pipefail
hardware="$1/Build/Products/Release-iphoneos"
simulator="$2/Build/Products/Release-iphonesimulator"
python3 - "$hardware" "$simulator" <<'PY'
import hashlib, json, pathlib, plistlib, subprocess, sys
expected = {
    'AskXuanCustomer': ('customer', '问玄东方', 'com.dongfang.customer', 'askxuan-customer'),
    'AskXuanMaster': ('master', '问玄大师', 'com.askxuan.master', 'askxuan-master'),
    'AskXuanAdmin': ('platform', '问玄管理台', 'com.askxuan.admin', 'askxuan-admin'),
    'AskXuanTemple': ('temple', '问玄寺院', 'com.askxuan.temple', 'askxuan-temple'),
}
products = []
for platform, folder in zip(['iphoneos','iphonesimulator'], sys.argv[1:]):
    icons = set()
    for name, identity in expected.items():
        bundle = pathlib.Path(folder, name + '.app')
        info = plistlib.loads((bundle / 'Info.plist').read_bytes())
        scheme = info['CFBundleURLTypes'][0]['CFBundleURLSchemes'][0]
        assert (info['ASKXUAN_ROLE'],info['CFBundleDisplayName'],info['CFBundleIdentifier'],scheme) == identity, name
        assert info['ASKXUAN_WEB_BASE_URL'].startswith('https://')
        assert info['DTPlatformName'] == platform and info['UIDeviceFamily'] == [1,2]
        assert 'AppIcon' == info['CFBundleIcons']['CFBundlePrimaryIcon']['CFBundleIconName']
        icon = hashlib.sha256((bundle/'AppIcon60x60@2x.png').read_bytes()).hexdigest()
        icons.add(icon)
        executable = bundle / info['CFBundleExecutable']
        archs = subprocess.check_output(['lipo','-archs',str(executable)], text=True).strip().split()
        assert 'arm64' in archs
        assert b'ASKXUAN_IOS_TEST_ORIGIN' not in executable.read_bytes()
        products.append(dict(target=name,role=identity[0],displayName=identity[1],bundle=identity[2],scheme=scheme,
                             iconSHA256=icon,architectures=archs,sdk=info['DTSDKName'],minimum=info['MinimumOSVersion']))
    assert len(icons) == len(expected)
print(json.dumps(products, ensure_ascii=False, indent=2))
PY
