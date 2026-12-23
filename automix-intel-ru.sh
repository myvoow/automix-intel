#!/bin/bash
# automix-intel-ru.sh: включает AutoMix из Apple Music на Mac с Intel (macOS 26 или новее).
#
#   bash automix-intel-ru.sh              устанавливает (или обновляет) и (пере)запускает Музыку
#   bash automix-intel-ru.sh --no-launch  только устанавливает, не трогая открытую Музыку
#   bash automix-intel-ru.sh uninstall    удаляет всё (закрывает Музыку)
#
# Нужны: Mac с Intel, macOS 26 или новее, инструменты Apple (Xcode Command Line Tools) и ослабленный
# AMFI (boot-arg amfi_get_out_of_my_way=1, как на большинстве хакинтошей с OpenCore).
# Системный том не изменяется. Музыка изменяется, только если открыть её через лаунчер.


# Остановка при первой ошибке или если переменная не существует.
set -euo pipefail

# Куда кладутся патч и лаунчер и где находится Музыка.
SUPPORT="$HOME/Library/Application Support/AutoMixEnabler"
DYLIB="$SUPPORT/AutoMixEnabler.dylib"
APP="$HOME/Applications/Music (AutoMix).app"
MUSIC=/System/Applications/Music.app

# Вывод: обычное сообщение, предупреждение, ошибка с остановкой.
say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33mвнимание:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31mошибка:\033[0m %s\n' "$*" >&2; exit 1; }

# Корректно закрывает Музыку и ждёт не более 10 секунд.
quit_music() {
  pgrep -xq Music || return 0
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 40); do pgrep -xq Music || return 0; sleep 0.25; done
  die "Музыка не закрылась. Закрой её вручную и запусти скрипт снова."
}

# Удаление: закрывает Музыку, удаляет патч и лаунчер, возвращает настройку по умолчанию.
if [[ "${1:-}" == "uninstall" ]]; then
  quit_music
  rm -rf "$SUPPORT" "$APP"
  defaults delete com.apple.Music TransitionStyle 2>/dev/null || true
  say "Удалено. Музыка будет открываться как обычно (настройка кроссфейда/AutoMix сброшена)."
  exit 0
fi

# --- проверки -----------------------------------------------------------------
# Нужен Mac с Intel: на чипах Apple AutoMix уже работает.
[[ "$(uname -m)" == "x86_64" ]] || die "Этот Mac не на Intel: AutoMix на нём уже работает."
# Не ниже macOS 26.
[[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]] || die "Для AutoMix нужна macOS 26 или новее."
# Для компиляции нужны инструменты Apple.
xcode-select -p >/dev/null 2>&1 || die "Сначала установи инструменты Apple: xcode-select --install"
# AMFI ослаблен? Если нет, только предупреждение: macOS, скорее всего, отклонит патч.
if ! sysctl -n kern.bootargs 2>/dev/null | grep -Eq 'amfi_get_out_of_my_way=(1|0x1)|amfi=0x80'; then
  warn "Похоже, AMFI не ослаблен (нет boot-arg amfi_get_out_of_my_way=1)."
  warn "macOS, скорее всего, не даст загрузить патч в Музыку. Всё равно продолжаю."
fi

# --- сборка патча ----------------------------------------------------
say "Сборка AutoMixEnabler.dylib"
mkdir -p "$SUPPORT"
# Записывает исходный код патча во временную папку.
SRC="$(mktemp -d)/AutoMixEnabler.m"
cat > "$SRC" <<'OBJC'
// Снова включает AutoMix в Музыке на Intel. В версии для Intel Apple жёстко задала замку AutoMix
// (внутреннее имя «Alchemy») значение NO, а MediaPlaybackCore разрешает умные переходы
// (плеер с переменной скоростью) только на внутренних Mac компании Apple.
// Мы заменяем только ответ этих методов.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>

// Журнал патча: по нему скрипт считает 5 замков.
static os_log_t gLog;
// Заменяет метод нашим и пишет в журнал, найден он или нет.
static void Override(Class cls, SEL sel, BOOL meta, id block) {
    Method m = !cls ? NULL : meta ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel);
    if (!m) { os_log_error(gLog, "missing %{public}s", sel_getName(sel)); return; }
    method_setImplementation(m, imp_implementationWithBlock(block));
    os_log(gLog, "patched %{public}c[%{public}s %{public}s]", meta ? '+' : '-', class_getName(cls), sel_getName(sel));
}

// Запускается сам при загрузке и ничего не делает вне Музыки.
__attribute__((constructor)) static void Init(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Music"]) return;
    gLog = os_log_create("dev.automixenabler", "init");
    // Замки 1 и 2: движок воспроизведения принимает умные переходы, затем обычные.
    Class engine = NSClassFromString(@"MPCPlaybackEngine");
    Override(engine, @selector(deviceSupportsSmartTransitions), YES, ^BOOL(id s) { return YES; });
    Override(engine, @selector(deviceSupportsTransitions), YES, ^BOOL(id s) { return YES; });
    // Замок 3: настройки Музыки считают AutoMix доступным.
    Override(NSClassFromString(@"MusicPlaybackPrefsModel"), @selector(hasAlchemy), NO, ^BOOL(id s) { return YES; });
    // Замок 4: очередь воспроизведения считает микс доступным.
    Class queue = NSClassFromString(@"ITPlayQueueModel");
    Override(queue, @selector(mixingAvailable), NO, ^BOOL(id s) { return YES; });
    // Замок 5: микс включён, если плеер сообщает, что переходы возможны.
    Override(queue, @selector(mixingEnabled), NO, ^BOOL(id s) {
        id player = ((id (*)(id, SEL))objc_msgSend)(s, @selector(player));
        id state = ((id (*)(id, SEL))objc_msgSend)(player, @selector(playerControlsState));
        return state ? ((BOOL (*)(id, SEL))objc_msgSend)(state, @selector(isTransitionsSupported)) : NO;
    });
}
OBJC
# Собирает для Intel, подписывает локально и кладёт патч на место.
clang -arch x86_64 -dynamiclib -fobjc-arc -O2 -framework Foundation -o "$SRC.dylib" "$SRC"
codesign -f -s - "$SRC.dylib" 2>/dev/null
mv -f "$SRC.dylib" "$DYLIB"   # замена одним действием: безопасно, даже если Музыка использует старый файл
# Удаляет временную папку.
rm -rf "$(dirname "$SRC")"

# --- лаунчер «Music (AutoMix)» -------------------------------------------------
say "Создание лаунчера: $APP"
# Начинает с пустого приложения и пишет небольшой скрипт, открывающий Музыку с патчем.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cat > "$APP/Contents/MacOS/launcher" <<'SH'
#!/bin/bash
# Открывает Музыку с патчем. Если она уже работает без него, предлагает перезапустить.
DYLIB="$HOME/Library/Application Support/AutoMixEnabler/AutoMixEnabler.dylib"
PID=$(pgrep -x Music | head -1)
if [[ -n "$PID" ]]; then
  # Патч уже загружен: просто показываем Музыку.
  if lsof -p "$PID" 2>/dev/null | grep -q AutoMixEnabler; then open -a Music; exit 0; fi
  # Иначе спрашиваем, прежде чем перезапустить Музыку.
  ANSWER=$(osascript -e 'button returned of (display dialog "Музыка открыта без AutoMix. Перезапустить?" buttons {"Не сейчас","Перезапустить"} default button "Перезапустить" with title "Music (AutoMix)")' 2>/dev/null)
  [[ "$ANSWER" == "Перезапустить" ]] || { open -a Music; exit 0; }
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1
  for _ in $(seq 1 40); do pgrep -xq Music || break; sleep 0.25; done
fi
# Открывает Музыку, заставляя её загрузить патч.
exec /usr/bin/open -a Music --env "DYLD_INSERT_LIBRARIES=$DYLIB"
SH
# Делает лаунчер исполняемым и берёт иконку Музыки.
chmod +x "$APP/Contents/MacOS/launcher"
cp "$MUSIC/Contents/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
# Описание приложения (имя, иконка, без значка в Dock).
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
# Подписывает лаунчер локально.
codesign -f -s - "$APP" 2>/dev/null

# --- включение AutoMix ----------------------------------------------------------
say "Переключение переходов на AutoMix"
# Включает переходы и выбирает AutoMix (1).
defaults write com.apple.Music TransitionsEnabled -bool true
defaults write com.apple.Music TransitionStyle -int 1

# --- запуск и проверка -----------------------------------------------------
# С --no-launch останавливаемся здесь.
if [[ "${1:-}" == "--no-launch" ]]; then
  say "Установлено. Закрой Музыку, когда удобно, и открой \"Music (AutoMix)\"."
  exit 0
fi
# Музыка открыта: спрашиваем перед перезапуском.
if pgrep -xq Music; then
  read -r -p "Музыка открыта, для загрузки патча её нужно перезапустить. Перезапустить сейчас? [Y/n] " REPLY </dev/tty || REPLY=n
  [[ "$REPLY" =~ ^[Nn] ]] && { say "Готово. Закрой Музыку и открой \"Music (AutoMix)\"."; exit 0; }
  quit_music
fi
# Открывает Музыку и даёт ей 8 секунд на загрузку патча.
say "Открытие Музыки через лаунчер"
open "$APP"
sleep 8
# Считает снятые замки в журнале: нужно 5.
PATCHED=$(/usr/bin/log show --last 30s --predicate 'subsystem == "dev.automixenabler"' 2>/dev/null | grep -c patched || true)
if [[ "$PATCHED" -ge 5 ]]; then
  say "AutoMix включён (снято замков: $PATCHED/5)."
  say "Всегда открывай Музыку через \"Music (AutoMix)\" (помести его в Dock вместо Музыки)."
else
  die "Музыка открылась, но патч не загрузился ($PATCHED/5). Скорее всего, AMFI всё ещё блокирует: прочитай примечание в начале скрипта."
fi
