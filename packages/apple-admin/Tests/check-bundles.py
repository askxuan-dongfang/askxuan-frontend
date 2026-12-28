"""Inspect six .app products or ZIP files. No signing profiles or private data are collected."""
from pathlib import Path
import json
import plistlib
import re
import subprocess
import sys
import tempfile

targets = {
    'com.dongfang.customer': ('用户', 'iOS'),
    'com.askxuan.master': ('大师', 'iOS'),
    'com.askxuan.admin': ('平台', 'iOS'),
    'com.askxuan.temple': ('寺院', 'iOS'),
    'com.askxuan.admin.mac': ('平台', 'macOS'),
    'com.askxuan.temple.mac': ('寺院', 'macOS'),
}
root = Path(__file__).resolve().parents[3]
native = ['apps/ios-customer/DongFangApp','apps/ios-master/MasterApp','apps/ios/Resources',
          'apps/macos-admin/AskXuanAdmin','packages/apple-admin/Identity','packages/apple-admin/Workspace',
          'packages/localization/native','packages/chat-native','packages/profile-native',
          'packages/shifang-native','packages/service-journey-native','packages/growth-native']
sources = [p for d in native for p in (root/d).rglob('*.swift')]
assert len(sources) > 100, 'Run against the full frontend repository'
for file in sources:
    assert not re.search(r'\b(WKWebView|UIWebView|SFSafariViewController|WebKit|loadHTMLString)\b',file.read_text()), str(file)
def read(cmd):
    return subprocess.check_output(cmd, text=True).strip()

def examine(app):
    contents = app/'Contents'
    base = contents if contents.is_dir() else app
    data = plistlib.loads((base/'Info.plist').read_bytes())
    identity = data['CFBundleIdentifier']
    role,platform = targets[identity]
    executable = (base/'MacOS' if contents.is_dir() else base)/data['CFBundleExecutable']
    assert data['DTPlatformName'] == ('macosx' if platform == 'macOS' else 'iphonesimulator')
    archs = read(['lipo','-archs',str(executable)]).split()
    assert 'arm64' in archs
    if platform == 'macOS':
        assert 'x86_64' in archs
    else:
        # Xcode simulates an independent application identifier in the Mach-O.
        # A signature applied only after linking has no simulated Keychain scope.
        image = executable.read_bytes()
        prefix = rb'<key>application-identifier</key>\s*<string>[A-Za-z0-9]+\.'
        assert b'__entitlements' in image and re.search(prefix + re.escape(identity.encode()) + rb'</string>',image), identity
    subprocess.run(['codesign','--verify','--strict','--deep',str(app)],check=True)
    resources = base/'Resources' if platform == 'macOS' else base
    for name in ['zh-Hant.json', 'native/Native-zh-Hant.json']:
        assert (resources/Path(name).name).read_bytes() == (root/'packages/localization'/name).read_bytes(), (identity,name)
    site = data.get('ASKXUAN_API_BASE_URL') or data.get('ASKXUAN_API_ORIGIN')
    assert site and site.startswith('https://'), identity
    assets = [p for p in base.rglob('*') if p.suffix.lower() in {'.html','.htm','.mjs','.js','.wasm'}]
    if identity=='com.dongfang.customer':
        for name in ['en.json','ShifangStudies.json','ShifangStudies.mesh']:
            assert (resources/name).read_bytes() == (root/'apps/ios-customer/DongFangApp/Resources'/name).read_bytes(), name
        # Keep the vendor metadata used by the native attribution view.
        assert (base/'DiyMaterials/sources.json').read_bytes() == (root/'packages/diy-materials/DiyMaterials/sources.json').read_bytes()
    if assets:
        raise RuntimeError(f'{identity} unexpected page assets: {[p.name for p in assets]}')
    binaries = [executable]
    for framework in base.rglob('*.framework'):
        name = framework/framework.stem
        if name.exists():
            binaries.append(name)
    for binary in binaries:
        dependencies = read(['otool','-L',str(binary)])
        assert 'WebKit.framework' not in dependencies and 'SafariServices.framework' not in dependencies, binary
    app_binary = executable.read_bytes()
    assert not any(s in app_binary for s in (b"ASKXUAN_LOCAL_INTERACTIVE", b"ASKXUAN_INTEGRATION_LOGIN",
                                               b"flow-login.json")), f"{identity} includes test launch support"
    if 'admin' in identity or 'temple' in identity:
        assert b'fixture.invalid' not in app_binary
    return dict(bundleID=identity,role=role,platform=platform,version=data['CFBundleShortVersionString'], build=data['CFBundleVersion'],
                architecture=archs,sdk=data['DTSDKName'],binariesChecked=len(binaries),webContainers=0,webUIResources=0)

results = []
for path in map(Path,sys.argv[1:]):
    with tempfile.TemporaryDirectory() as tmp:
        if path.suffix=='.zip':
            subprocess.run(['ditto','-xk',str(path),tmp],check=True)
            app, = list(Path(tmp).glob('*.app'))
        else:
            app=path
        results.append(examine(app))
assert len({r['bundleID'] for r in results})==len(results)
assert len({r['build'] for r in results})==1, 'Application build numbers differ'
assert {r['bundleID'] for r in results} == set(targets), 'Expected six independent Apple products'
print(json.dumps(dict(checkedNativeSources=len(sources),products=results),ensure_ascii=False,indent=2))
