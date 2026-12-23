#!/bin/bash
# automix-intel-fr.sh : active AutoMix d'Apple Music sur les Mac Intel (macOS 26 ou plus).
#
#   bash automix-intel-fr.sh              installe (ou met à jour), puis (re)lance Musique
#   bash automix-intel-fr.sh --no-launch  installe seulement, sans toucher à Musique si elle est ouverte
#   bash automix-intel-fr.sh uninstall    enlève tout (quitte Musique)
#
# Il faut : un Mac Intel, macOS 26 ou plus, les outils Apple (Xcode Command Line Tools) et AMFI
# désactivé (boot-arg amfi_get_out_of_my_way=1, comme sur la plupart des Hackintosh OpenCore).
# Rien n'est modifié sur le volume système. Musique n'est modifiée que si on l'ouvre avec le lanceur.


# S'arrête à la première erreur, ou si une variable n'existe pas.
set -euo pipefail

# Où vont le correctif et le lanceur, et où se trouve Musique.
SUPPORT="$HOME/Library/Application Support/AutoMixEnabler"
DYLIB="$SUPPORT/AutoMixEnabler.dylib"
APP="$HOME/Applications/Music (AutoMix).app"
MUSIC=/System/Applications/Music.app

# Affichage : message normal, avertissement, erreur qui arrête tout.
say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33mattention :\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31merreur :\033[0m %s\n' "$*" >&2; exit 1; }

# Quitte Musique proprement et attend 10 secondes au plus.
quit_music() {
  pgrep -xq Music || return 0
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 40); do pgrep -xq Music || return 0; sleep 0.25; done
  die "Musique ne s'est pas fermée. Quitte-la à la main, puis relance ce script."
}

# Désinstallation : quitte Musique, supprime le correctif et le lanceur, remet le réglage par défaut.
if [[ "${1:-}" == "uninstall" ]]; then
  quit_music
  rm -rf "$SUPPORT" "$APP"
  defaults delete com.apple.Music TransitionStyle 2>/dev/null || true
  say "Enlevé. Musique s'ouvrira normalement (réglage fondu/AutoMix remis à zéro)."
  exit 0
fi

# --- contrôles -----------------------------------------------------------------
# Mac Intel obligatoire : sur puce Apple, AutoMix marche déjà.
[[ "$(uname -m)" == "x86_64" ]] || die "Ce Mac n'est pas un Intel : AutoMix y marche déjà."
# macOS 26 au minimum.
[[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]] || die "AutoMix demande macOS 26 ou plus récent."
# Outils Apple présents, pour pouvoir compiler.
xcode-select -p >/dev/null 2>&1 || die "Installe d'abord les outils Apple : xcode-select --install"
# AMFI désactivé ? Sinon, simple avertissement : macOS refusera sans doute le correctif.
if ! sysctl -n kern.bootargs 2>/dev/null | grep -Eq 'amfi_get_out_of_my_way=(1|0x1)|amfi=0x80'; then
  warn "AMFI n'a pas l'air désactivé (pas de boot-arg amfi_get_out_of_my_way=1)."
  warn "macOS refusera sans doute de charger le correctif dans Musique. Je continue quand même."
fi

# --- compilation du correctif ----------------------------------------------------
say "Compilation de AutoMixEnabler.dylib"
mkdir -p "$SUPPORT"
# Écrit le code source du correctif dans un dossier temporaire.
SRC="$(mktemp -d)/AutoMixEnabler.m"
cat > "$SRC" <<'OBJC'
// Réactive AutoMix dans Musique sur Intel. Dans la version Intel, Apple a mis le verrou d'AutoMix
// (nom interne « Alchemy ») sur NON en dur, et MediaPlaybackCore n'autorise les transitions
// intelligentes (lecteur à vitesse variable) que sur les Mac internes d'Apple.
// On remplace seulement la réponse de ces méthodes.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>

// Journal du correctif : c'est là que le script compte les 5 verrous.
static os_log_t gLog;
// Remplace une méthode par la nôtre, et note dans le journal si elle a été trouvée ou non.
static void Override(Class cls, SEL sel, BOOL meta, id block) {
    Method m = !cls ? NULL : meta ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel);
    if (!m) { os_log_error(gLog, "missing %{public}s", sel_getName(sel)); return; }
    method_setImplementation(m, imp_implementationWithBlock(block));
    os_log(gLog, "patched %{public}c[%{public}s %{public}s]", meta ? '+' : '-', class_getName(cls), sel_getName(sel));
}

// Se lance tout seul au chargement, et ne fait rien en dehors de Musique.
__attribute__((constructor)) static void Init(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Music"]) return;
    gLog = os_log_create("dev.automixenabler", "init");
    // Verrous 1 et 2 : le moteur de lecture accepte les transitions intelligentes, puis les transitions.
    Class engine = NSClassFromString(@"MPCPlaybackEngine");
    Override(engine, @selector(deviceSupportsSmartTransitions), YES, ^BOOL(id s) { return YES; });
    Override(engine, @selector(deviceSupportsTransitions), YES, ^BOOL(id s) { return YES; });
    // Verrou 3 : les réglages de Musique considèrent AutoMix comme disponible.
    Override(NSClassFromString(@"MusicPlaybackPrefsModel"), @selector(hasAlchemy), NO, ^BOOL(id s) { return YES; });
    // Verrou 4 : la file d'attente considère le mix comme disponible.
    Class queue = NSClassFromString(@"ITPlayQueueModel");
    Override(queue, @selector(mixingAvailable), NO, ^BOOL(id s) { return YES; });
    // Verrou 5 : le mix est actif si le lecteur dit que les transitions sont possibles.
    Override(queue, @selector(mixingEnabled), NO, ^BOOL(id s) {
        id player = ((id (*)(id, SEL))objc_msgSend)(s, @selector(player));
        id state = ((id (*)(id, SEL))objc_msgSend)(player, @selector(playerControlsState));
        return state ? ((BOOL (*)(id, SEL))objc_msgSend)(state, @selector(isTransitionsSupported)) : NO;
    });
}
OBJC
# Compile pour Intel, signe localement, puis met le correctif à sa place.
clang -arch x86_64 -dynamiclib -fobjc-arc -O2 -framework Foundation -o "$SRC.dylib" "$SRC"
codesign -f -s - "$SRC.dylib" 2>/dev/null
mv -f "$SRC.dylib" "$DYLIB"   # remplacement d'un seul coup : sans danger même si Musique utilise l'ancien
# Supprime le dossier temporaire.
rm -rf "$(dirname "$SRC")"

# --- lanceur « Music (AutoMix) » -------------------------------------------------
say "Création du lanceur : $APP"
# Repart d'une app vide, puis écrit le petit script qui ouvre Musique avec le correctif.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cat > "$APP/Contents/MacOS/launcher" <<'SH'
#!/bin/bash
# Ouvre Musique avec le correctif. Si elle tourne déjà sans lui, propose de la redémarrer.
DYLIB="$HOME/Library/Application Support/AutoMixEnabler/AutoMixEnabler.dylib"
PID=$(pgrep -x Music | head -1)
if [[ -n "$PID" ]]; then
  # Correctif déjà chargé : on affiche juste Musique.
  if lsof -p "$PID" 2>/dev/null | grep -q AutoMixEnabler; then open -a Music; exit 0; fi
  # Sinon, on demande avant de redémarrer Musique.
  ANSWER=$(osascript -e 'button returned of (display dialog "Musique est ouverte sans AutoMix. La redémarrer ?" buttons {"Pas maintenant","Redémarrer"} default button "Redémarrer" with title "Music (AutoMix)")' 2>/dev/null)
  [[ "$ANSWER" == "Redémarrer" ]] || { open -a Music; exit 0; }
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1
  for _ in $(seq 1 40); do pgrep -xq Music || break; sleep 0.25; done
fi
# Ouvre Musique en lui faisant charger le correctif.
exec /usr/bin/open -a Music --env "DYLD_INSERT_LIBRARIES=$DYLIB"
SH
# Rend le lanceur exécutable et reprend l'icône de Musique.
chmod +x "$APP/Contents/MacOS/launcher"
cp "$MUSIC/Contents/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
# Fiche d'identité de l'app (nom, icône, pas d'icône dans le Dock).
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
# Signe le lanceur localement.
codesign -f -s - "$APP" 2>/dev/null

# --- activation d'AutoMix ----------------------------------------------------------
say "Réglage des transitions sur AutoMix"
# Active les transitions, puis choisit AutoMix (1).
defaults write com.apple.Music TransitionsEnabled -bool true
defaults write com.apple.Music TransitionStyle -int 1

# --- lancement et vérification -----------------------------------------------------
# Avec --no-launch, on s'arrête ici.
if [[ "${1:-}" == "--no-launch" ]]; then
  say "Installé. Quitte Musique quand tu veux, puis ouvre \"Music (AutoMix)\"."
  exit 0
fi
# Musique est ouverte : on demande avant de la redémarrer.
if pgrep -xq Music; then
  read -r -p "Musique est ouverte et doit redémarrer pour charger le correctif. Redémarrer maintenant ? [O/n] " REPLY </dev/tty || REPLY=n
  [[ "$REPLY" =~ ^[Nn] ]] && { say "Terminé. Quitte Musique, puis ouvre \"Music (AutoMix)\"."; exit 0; }
  quit_music
fi
# Ouvre Musique et lui laisse 8 secondes pour charger le correctif.
say "Ouverture de Musique avec le lanceur"
open "$APP"
sleep 8
# Compte les verrous levés dans le journal : il en faut 5.
PATCHED=$(/usr/bin/log show --last 30s --predicate 'subsystem == "dev.automixenabler"' 2>/dev/null | grep -c patched || true)
if [[ "$PATCHED" -ge 5 ]]; then
  say "AutoMix activé ($PATCHED/5 verrous levés)."
  say "Ouvre toujours Musique avec \"Music (AutoMix)\" (mets-la dans le Dock à la place de Musique)."
else
  die "Musique s'est ouverte, mais le correctif ne s'est pas chargé ($PATCHED/5). AMFI bloque sans doute encore : lis la note en haut de ce script."
fi
