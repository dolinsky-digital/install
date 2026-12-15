#!/bin/bash
# AI Production Engine: one-command install for editors (Mac, or Windows with Ubuntu/WSL). Daniel, 13 Dec 2026.
#   curl -fsSL https://raw.githubusercontent.com/dolinsky-digital/install/main/install.sh | bash
# Safe to run again: it repairs or updates an existing install and keeps ads/, .env and My_Lessons.md.
set -e
ORG=dolinsky-digital
E="$HOME/Documents/ai-production-engine"
OS=$(uname)
say(){ printf '\n\033[1;36m== %s\033[0m\n' "$1"; }
die(){ printf '\n\033[1;31mSTOP: %s\033[0m\nTake a screenshot of this window and send it to Daniel.\n' "$1"; exit 1; }
ask(){ local a; read -r -p "$1" a </dev/tty; echo "$a"; }

say "1/8 Basic tools"
if [ "$OS" = Darwin ]; then
  if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install >/dev/null 2>&1 || true
    echo "A small window opened: click Install, then Agree. When it is finished, paste the same install line again."; exit 0
  fi
  PY=/usr/bin/python3
else
  echo "Type your Ubuntu password if it asks (you won't see the letters)."
  sudo apt-get update -qq && sudo apt-get install -y -qq python3 python3-venv python3-pip git curl unzip >/dev/null
  PY=python3
fi
mkdir -p "$HOME/.local/bin"; export PATH="$HOME/.local/bin:$PATH"

say "2/8 GitHub tool"
if ! command -v gh >/dev/null; then
  V=$(curl -fsSL https://api.github.com/repos/cli/cli/releases/latest | $PY -c "import json,sys;print(json.load(sys.stdin)['tag_name'][1:])")
  A=$(uname -m); case "$A" in arm64|aarch64) A=arm64;; *) A=amd64;; esac
  T=$(mktemp -d)
  if [ "$OS" = Darwin ]; then
    curl -fsSL -o "$T/gh.zip" "https://github.com/cli/cli/releases/download/v$V/gh_${V}_macOS_${A}.zip" && unzip -q "$T/gh.zip" -d "$T"
  else
    curl -fsSL "https://github.com/cli/cli/releases/download/v$V/gh_${V}_linux_${A}.tar.gz" | tar xz -C "$T"
  fi
  cp "$T"/gh_*/bin/gh "$HOME/.local/bin/gh"; rm -rf "$T"
fi
gh --version | head -1

say "3/8 Your brand and pod"
case "${BOT_BRAND:-$(ask 'Which brand do you edit for? Type 1 for Holy or 2 for Numy, then Enter: ')}" in
  1|holy|Holy) BRAND=holy;; 2|numy|Numy) BRAND=numy;; *) die "type 1 or 2";;
esac
POD=${BOT_POD:-$(ask 'Your POD code, for example holy1-daniel-01, then Enter: ' | tr -d ' ')}
POD=${POD%%@*}
[ -n "$POD" ] || die "no POD code typed"

say "4/8 Log in to GitHub"
if ! gh auth status >/dev/null 2>&1; then
  echo "Press Enter at every question (Enter = yes). A one-time code XXXX-XXXX appears and your browser opens: log in with YOUR GitHub account, type that code, click Authorize."
  gh auth login --web --git-protocol https --hostname github.com </dev/tty
fi
gh auth setup-git
GU=$(gh api user --jq .login)
gh repo view $ORG/engine >/dev/null 2>&1 && gh repo view $ORG/brand-$BRAND >/dev/null 2>&1 \
  || die "your GitHub account ($GU) has no access yet. Send Daniel your GitHub username: $GU . When he says it's done, paste the install line again."

say "5/8 Download the engine"
mkdir -p "$HOME/Documents"
if [ -d "$E" ] && [ ! -d "$E/.git" ]; then          # an old ZIP install: keep the ads and keys, replace the rest
  OLD="$E-zip-$(date +%Y%m%d-%H%M)"; mv "$E" "$OLD"; echo "Old ZIP version kept at $OLD"
fi
if [ -d "$E/.git" ]; then git -C "$E" fetch -q origin && git -C "$E" reset -q --hard origin/main
else git clone -q "https://github.com/$ORG/engine.git" "$E"; fi
if [ -n "$OLD" ]; then
  [ -d "$OLD/ads" ] && mv "$OLD/ads" "$E/ads"
  [ -f "$OLD/.env" ] && cp "$OLD/.env" "$E/.env"
  [ -d "$OLD/.venv" ] && mv "$OLD/.venv" "$E/.venv"
fi
BP="$E/Brand_Pack"
if [ -d "$BP" ] && [ ! -d "$BP/.git" ]; then mv "$BP" "$E/Brand_Pack_old_$(date +%Y%m%d-%H%M)"; fi
if [ -d "$BP/.git" ]; then git -C "$BP" fetch -q origin && git -C "$BP" reset -q --hard origin/main
else git clone -q "https://github.com/$ORG/brand-$BRAND.git" "$BP"; fi
rm -f "$E/.owner"
printf '{"pod": "%s", "brand": "%s", "github": "%s"}\n' "$POD" "$BRAND" "$GU" > "$E/.editor"
mkdir -p "$E/ads"; touch "$BP/My_Lessons.md"

say "6/8 Video tools (5-20 minutes, about 1 GB)"
cd "$E"
if [ "$OS" = Darwin ]; then
  [ -d .venv ] || $PY -m venv .venv
else
  # The packages are pinned for Python 3.9 (the Mac's). Ubuntu ships a newer Python, so give the bot its own 3.9.
  command -v uv >/dev/null || curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh >/dev/null 2>&1 || die "could not install the Python tool (uv)"
  if [ -x .venv/bin/python ] && ! .venv/bin/python -c 'import sys; sys.exit(sys.version_info[:2] != (3, 9))'; then rm -rf .venv; fi
  [ -d .venv ] || uv venv -q --seed --python 3.9 .venv || die "could not set up Python 3.9"
fi
.venv/bin/pip install --upgrade pip -q
.venv/bin/pip install -r requirements.txt -q
ln -sf "$(.venv/bin/python -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())')" .venv/bin/ffmpeg
.venv/bin/python -c "import cv2, numpy, librosa, faster_whisper, imageio_ffmpeg" 2>/dev/null || die "the video tools did not install"

say "7/8 Gemini key"
if grep -q "^GEMINI_API_KEY=." .env 2>/dev/null; then echo "Key already saved."
else
  K=${BOT_GEMINI:-$(ask 'Paste the Gemini key Daniel sent you, then Enter: ' | tr -d ' ')}
  [ -n "$K" ] || die "no key pasted"
  echo "GEMINI_API_KEY=$K" >> .env; chmod 600 .env; echo "Saved."
fi

say "8/8 Claude Code and the 'bot' shortcut"
command -v claude >/dev/null || curl -fsSL https://claude.ai/install.sh | bash
RC="$HOME/.bashrc"; [ "$OS" = Darwin ] && RC="$HOME/.zshrc"
touch "$RC"; grep -v "alias bot=" "$RC" > "$RC.tmp" || true; mv "$RC.tmp" "$RC"
echo "alias bot='bash \"$E/scripts/bot_start.sh\"'" >> "$RC"
grep -q '.local/bin' "$RC" || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$RC"

$PY "$E/scripts/engine_guard.py" alert ":tada: New editor installed" "GitHub: \`$GU\`   ·   $(uname -s | sed 's/Darwin/Mac/')" || true
printf '\n\033[1;32mINSTALL DONE.\033[0m Close this window, open it again, type  bot  and press Enter.\n'
