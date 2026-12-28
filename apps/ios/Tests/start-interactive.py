"""Launch the installed iOS Debug build against the local disposable native-flows stack."""
import argparse
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import time

APPS = {
    "customer": "com.dongfang.customer",
    "master": "com.askxuan.master",
    "platform": "com.askxuan.admin",
    "temple": "com.askxuan.temple",
}
WORKSPACE = Path(__file__).resolve().parents[4]


def command(*args):
    return subprocess.check_output(args, text=True, timeout=180).strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("role", choices=APPS)
    parser.add_argument("--udid", required=True, help="The dedicated test simulator must be booted")
    parser.add_argument("--backend", type=Path, default=WORKSPACE / "askXuan-backend")
    parser.add_argument("--open", help="Native path, for example /m/fulfillment or /admin/commerce/categories")
    args = parser.parse_args()
    role = args.role
    device = args.udid
    api = "http://127.0.0.1:28080/api/v1"
    work = Path(os.environ["NATIVE_FLOW_LAB"]).resolve()
    if not (work / "run.id").is_file() or not (work / "jwt.secret").is_file():
        parser.error("Expected the temporary directory created by scripts/dev/native-flows/run.py")
    bid = APPS[role]
    admin = role in ("platform", "temple")
    scheme = "admin" if role == "platform" else role
    root = {"platform": "/admin", "temple": "/temple", "master": "/m", "customer": "/c"}[role]
    if args.open and not args.open.startswith(root + "/"):
        parser.error("The path must belong to the selected role")
    app = Path(command("xcrun", "simctl", "get_app_container", device, bid, "app"))
    info = plistlib.loads((app / "Info.plist").read_bytes())
    dylib = app / (info["CFBundleExecutable"] + ".debug.dylib")
    if info["DTPlatformName"] != "iphonesimulator" or not dylib.is_file() or b"ASKXUAN_LOCAL_INTERACTIVE" not in dylib.read_bytes():
        parser.error("Install the Debug build first. Management targets need -DNATIVE_ADMIN_CHECK.")
    folder = Path(command("xcrun", "simctl", "get_app_container", device, bid, "data")) / "tmp"
    filename = folder / ("flow.input" if admin else "flow-login.json")
    if admin:
        helper = args.backend.resolve() / "scripts/dev/native-flows/lab.py"
        subprocess.run([sys.executable, helper, "input", role], check=True)
    source = work / (role + (".input" if admin else ".login"))
    # The file itself is never passed as a command-line argument, or stored in source control.
    env = dict(os.environ, SIMCTL_CHILD_ASKXUAN_LOCAL_INTERACTIVE="1",
               SIMCTL_CHILD_ASKXUAN_JOURNEY_API_URL=api, SIMCTL_CHILD_ASKXUAN_LOCAL_ACCEPTANCE="1",
               SIMCTL_CHILD_ASKXUAN_INTEGRATION_LOGIN=str(filename),
               SIMCTL_CHILD_ASKXUAN_FLOW_LOG=str(folder / "admin-http.txt"))
    try:
        shutil.copyfile(source, filename)
        subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", device, bid,
                        "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"],
                       env=env, check=True, timeout=180)
        for _ in range(300):
            if not filename.exists():
                break
            time.sleep(.2)
        else:
            raise RuntimeError("Debug app did not consume the local login file")
    finally:
        filename.unlink(missing_ok=True)
        if admin:
            source.unlink(missing_ok=True)
    if args.open:
        command("xcrun", "simctl", "openurl", device, "askxuan-" + scheme + "://open" + args.open)


if __name__ == "__main__":
    os.umask(0o077)
    main()
