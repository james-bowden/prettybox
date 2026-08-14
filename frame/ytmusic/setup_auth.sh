#!/bin/bash
# Set up YouTube Music authentication for fetch_history.py.
#
# Why this needs you: ytmusicapi has two auth paths and only one of them works.
#
#   oauth   -- BROKEN since 2025-08-29. The device flow still completes and
#              writes a valid token, but YouTube rejects that token on the
#              /youtubei/ endpoints every authenticated call uses, so
#              everything 400s with "Request contains an invalid argument".
#              Upstream issue sigma67/ytmusicapi#813, still open; the
#              maintainer's own recommendation there is "use browser based
#              auth instead". Their test suite quietly swapped the oauth
#              fixture for a browser one.
#
#   browser -- works. It reuses the session you already have in your browser,
#              which means copying the request headers out of devtools by hand.
#              There is no unattended substitute for this step.
#
# So: this script cannot log you in on its own. It walks you through the copy
# and then does the rest. Nothing here reads your browser profile or cookies.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV="$HERE/../../ytmusic-venv"
OUT="$HERE/browser.json"

if [ ! -x "$VENV/bin/ytmusicapi" ]; then
  echo "No venv at $VENV -- create it with:"
  echo "  python3 -m venv $VENV && $VENV/bin/pip install ytmusicapi Pillow"
  exit 1
fi

cat <<'STEPS'
================================================================
 YouTube Music browser authentication
================================================================

In your browser, on the browser profile you use for YouTube Music:

 1. Open a new tab and go to   https://music.youtube.com
    Make sure you are logged in to the right account (check the avatar
    top-right -- if your browser has you in a different profile/space, switch first,
    the headers are tied to whichever account the tab is logged into).

 2. Open devtools:  Cmd-Option-I     Select the "Network" tab.

 3. Type  /browse  in the devtools filter box.

 4. Click "Library" in the YouTube Music top bar to force a request.
    A row named  browse?...  appears, Status 200, Method POST.

 5. Right-click that row -> Copy -> "Copy request headers".
    (If your browser's devtools only offers "Copy as fetch (Node.js)", that works
    too -- paste it and this tool will pull the headers out of it.)

 6. Come back here and press Return.

The paste must contain a `cookie:` line and an `authorization:` line whose
value starts with SAPISIDHASH -- without those the setup will refuse it.

STEPS

read -r -p "Press Return once the headers are on your clipboard... " _

if [ -z "$(pbpaste 2>/dev/null || true)" ]; then
  echo "Clipboard is empty -- copy the request headers and run this again."
  exit 1
fi

# Piping from pbpaste rather than pasting into the prompt on purpose:
# Terminal.app truncates an interactive stdin paste at 1024 characters, and a
# YouTube Music cookie is far longer than that. This is the documented macOS
# workaround.
pbpaste | "$VENV/bin/ytmusicapi" browser --file "$OUT"

chmod 600 "$OUT"

echo
echo "Wrote $OUT (chmod 600)."
echo "This file IS a credential -- it contains your live session cookie."
echo "It is covered by .gitignore in this folder. Do not copy it elsewhere."
echo
echo "Verify and pull your history with:"
echo "  $VENV/bin/python $HERE/fetch_history.py"
