#!/bin/bash
# automix-intel-en.sh: enables Apple Music's AutoMix on Intel Macs (macOS 26 or later).
#
#   bash automix-intel-en.sh              installs (or updates), then (re)launches Music
#   bash automix-intel-en.sh --no-launch  installs only, leaves Music alone if it is open
#   bash automix-intel-en.sh uninstall    removes everything (quits Music)
#
# You need: an Intel Mac, macOS 26 or later, Apple's tools (Xcode Command Line Tools) and AMFI
# disabled (boot-arg amfi_get_out_of_my_way=1, as on most OpenCore Hackintoshes).
# Nothing is changed on the system volume. Music is only modified when opened with the launcher.


# Stop at the first error, or if a variable does not exist.
set -euo pipefail

# Where the patch and the launcher go, and where Music is.
SUPPORT="$HOME/Library/Application Support/AutoMixEnabler"
DYLIB="$SUPPORT/AutoMixEnabler.dylib"
APP="$HOME/Applications/Music (AutoMix).app"
MUSIC=/System/Applications/Music.app

# Output: normal message, warning, error that stops everything.
say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# Quit Music cleanly and wait 10 seconds at most.
quit_music() {
  pgrep -xq Music || return 0
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 40); do pgrep -xq Music || return 0; sleep 0.25; done
  die "Music did not quit. Quit it by hand, then run this script again."
}

# Uninstall: quit Music, delete the patch and the launcher, restore the default setting.
if [[ "${1:-}" == "uninstall" ]]; then
  quit_music
  rm -rf "$SUPPORT" "$APP"
  defaults delete com.apple.Music TransitionStyle 2>/dev/null || true
  say "Removed. Music will open normally (crossfade/AutoMix setting reset)."
  exit 0
fi

# --- checks -----------------------------------------------------------------
# Intel Mac required: on Apple silicon, AutoMix already works.
[[ "$(uname -m)" == "x86_64" ]] || die "This Mac is not an Intel one: AutoMix already works on it."
# macOS 26 at least.
[[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]] || die "AutoMix requires macOS 26 or later."
# Apple's tools must be present to compile.
xcode-select -p >/dev/null 2>&1 || die "Install Apple's tools first: xcode-select --install"
# AMFI disabled? If not, just a warning: macOS will probably reject the patch.
if ! sysctl -n kern.bootargs 2>/dev/null | grep -Eq 'amfi_get_out_of_my_way=(1|0x1)|amfi=0x80'; then
  warn "AMFI does not look disabled (no amfi_get_out_of_my_way=1 boot-arg)."
  warn "macOS will probably refuse to load the patch into Music. Continuing anyway."
fi

# --- building the patch ----------------------------------------------------
say "Building AutoMixEnabler.dylib"
mkdir -p "$SUPPORT"
# Write the patch source code to a temporary folder.
SRC="$(mktemp -d)/AutoMixEnabler.m"
cat > "$SRC" <<'OBJC'
// Re-enables AutoMix in Music on Intel. In the Intel build, Apple hard-coded the AutoMix lock
// (internal name "Alchemy") to NO, and MediaPlaybackCore only allows smart transitions
// (variable-speed player) on Apple's internal Macs.
// We only replace what these methods return.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>

// Patch log: this is where the script counts the 5 locks.
static os_log_t gLog;
// Replace a method with ours, and log whether it was found or not.
static void Override(Class cls, SEL sel, BOOL meta, id block) {
    Method m = !cls ? NULL : meta ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel);
    if (!m) { os_log_error(gLog, "missing %{public}s", sel_getName(sel)); return; }
    method_setImplementation(m, imp_implementationWithBlock(block));
    os_log(gLog, "patched %{public}c[%{public}s %{public}s]", meta ? '+' : '-', class_getName(cls), sel_getName(sel));
}

// Runs by itself on load, and does nothing outside Music.
__attribute__((constructor)) static void Init(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Music"]) return;
    gLog = os_log_create("dev.automixenabler", "init");
    // Locks 1 and 2: the playback engine accepts smart transitions, then transitions.
    Class engine = NSClassFromString(@"MPCPlaybackEngine");
    Override(engine, @selector(deviceSupportsSmartTransitions), YES, ^BOOL(id s) { return YES; });
    Override(engine, @selector(deviceSupportsTransitions), YES, ^BOOL(id s) { return YES; });
    // Lock 3: Music's settings treat AutoMix as available.
    Override(NSClassFromString(@"MusicPlaybackPrefsModel"), @selector(hasAlchemy), NO, ^BOOL(id s) { return YES; });
    // Lock 4: the play queue treats mixing as available.
    Class queue = NSClassFromString(@"ITPlayQueueModel");
    Override(queue, @selector(mixingAvailable), NO, ^BOOL(id s) { return YES; });
    // Lock 5: mixing is on if the player says transitions are possible.
    Override(queue, @selector(mixingEnabled), NO, ^BOOL(id s) {
        id player = ((id (*)(id, SEL))objc_msgSend)(s, @selector(player));
        id state = ((id (*)(id, SEL))objc_msgSend)(player, @selector(playerControlsState));
        return state ? ((BOOL (*)(id, SEL))objc_msgSend)(state, @selector(isTransitionsSupported)) : NO;
    });
}
OBJC
# Build for Intel, sign locally, then put the patch in place.
clang -arch x86_64 -dynamiclib -fobjc-arc -O2 -framework Foundation -o "$SRC.dylib" "$SRC"
codesign -f -s - "$SRC.dylib" 2>/dev/null
mv -f "$SRC.dylib" "$DYLIB"   # replaced in one go: safe even if Music is using the old one
# Delete the temporary folder.
rm -rf "$(dirname "$SRC")"

# --- "Music (AutoMix)" launcher -------------------------------------------------
say "Creating the launcher: $APP"
# Start from an empty app, then write the small script that opens Music with the patch.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cat > "$APP/Contents/MacOS/launcher" <<'SH'
#!/bin/bash
# Opens Music with the patch. If it is already running without it, offers to restart it.
DYLIB="$HOME/Library/Application Support/AutoMixEnabler/AutoMixEnabler.dylib"
PID=$(pgrep -x Music | head -1)
if [[ -n "$PID" ]]; then
  # Patch already loaded: just show Music.
  if lsof -p "$PID" 2>/dev/null | grep -q AutoMixEnabler; then open -a Music; exit 0; fi
  # Otherwise, ask before restarting Music.
  ANSWER=$(osascript -e 'button returned of (display dialog "Music is open without AutoMix. Restart it?" buttons {"Not now","Restart"} default button "Restart" with title "Music (AutoMix)")' 2>/dev/null)
  [[ "$ANSWER" == "Restart" ]] || { open -a Music; exit 0; }
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1
  for _ in $(seq 1 40); do pgrep -xq Music || break; sleep 0.25; done
fi
# Open Music and make it load the patch.
exec /usr/bin/open -a Music --env "DYLD_INSERT_LIBRARIES=$DYLIB"
SH
# Make the launcher executable and reuse Music's icon.
chmod +x "$APP/Contents/MacOS/launcher"
cp "$MUSIC/Contents/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
# App info file (name, icon, no Dock icon).
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.automixenabler.launcher</string>
  <key>CFBundleName</key><string>Music (AutoMix)</string>
  <key>CFBundleExecutable</key><string>launcher</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
# Sign the launcher locally.
codesign -f -s - "$APP" 2>/dev/null

# --- enabling AutoMix ----------------------------------------------------------
say "Setting transitions to AutoMix"
# Turn transitions on, then pick AutoMix (1).
defaults write com.apple.Music TransitionsEnabled -bool true
defaults write com.apple.Music TransitionStyle -int 1

# --- launch and check -----------------------------------------------------
# With --no-launch, stop here.
if [[ "${1:-}" == "--no-launch" ]]; then
  say "Installed. Quit Music whenever you want, then open \"Music (AutoMix)\"."
  exit 0
fi
# Music is open: ask before restarting it.
if pgrep -xq Music; then
  read -r -p "Music is open and must restart to load the patch. Restart now? [Y/n] " REPLY </dev/tty || REPLY=n
  [[ "$REPLY" =~ ^[Nn] ]] && { say "Done. Quit Music, then open \"Music (AutoMix)\"."; exit 0; }
  quit_music
fi
# Open Music and give it 8 seconds to load the patch.
say "Opening Music with the launcher"
open "$APP"
sleep 8
# Count the unlocked locks in the log: 5 are needed.
PATCHED=$(/usr/bin/log show --last 30s --predicate 'subsystem == "dev.automixenabler"' 2>/dev/null | grep -c patched || true)
if [[ "$PATCHED" -ge 5 ]]; then
  say "AutoMix enabled ($PATCHED/5 locks removed)."
  say "Always open Music with \"Music (AutoMix)\" (put it in the Dock in place of Music)."
else
  die "Music opened, but the patch did not load ($PATCHED/5). AMFI is probably still blocking it: read the note at the top of this script."
fi
