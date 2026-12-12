#!/usr/bin/env python3
"""azooKey を有効な第三者の入力ソースに足す。ほかの入力ソースは消さない。

引数で別の domain か plist のパスを渡せる(手で試すとき用)。
"""

import plistlib
import subprocess
import sys

DEFAULTS = "/usr/bin/defaults"
DOMAIN = "com.apple.inputsources"
KEY = "AppleEnabledThirdPartyInputSources"

AZOOKEY_BUNDLE_ID = "dev.ensan.inputmethod.azooKeyMac"

AZOOKEY_SOURCES = [
    {
        "Bundle ID": AZOOKEY_BUNDLE_ID,
        "InputSourceKind": "Keyboard Input Method",
    },
    {
        "Bundle ID": AZOOKEY_BUNDLE_ID,
        # TISInputSourceID(…azooKeyMac.Japanese)ではなく、
        # azooKey の Info.plist の tsInputModeListKey のキーを書く。
        "Input Mode": "com.apple.inputmethod.Japanese",
        "InputSourceKind": "Input Mode",
    },
]


def main() -> int:
    domain = sys.argv[1] if len(sys.argv) > 1 else DOMAIN

    # plist を直接書き換えると cfprefsd のキャッシュに上書きされうるので、defaults を通す。
    exported = subprocess.run(
        [DEFAULTS, "export", domain, "-"], check=True, capture_output=True
    ).stdout
    data = plistlib.loads(exported)

    sources = data.setdefault(KEY, [])
    missing = [source for source in AZOOKEY_SOURCES if source not in sources]
    if not missing:
        print("azooKey input source is already configured.")
        return 0

    sources.extend(missing)
    subprocess.run(
        [DEFAULTS, "import", domain, "-"], check=True, input=plistlib.dumps(data)
    )
    print("Configured azooKey input source.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, subprocess.CalledProcessError, plistlib.InvalidFileException) as e:
        # 入力ソースを足せなくても switch は止めない(画面から手で足せる)。
        print(f"warning: could not configure azooKey input source: {e}", file=sys.stderr)
