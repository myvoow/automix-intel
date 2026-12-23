#!/bin/bash
# automix-intel-cn.sh：在 Intel Mac 上启用 Apple Music 的 AutoMix（macOS 26 或更高版本）。
#
#   bash automix-intel-cn.sh              安装（或更新），然后（重新）打开“音乐”
#   bash automix-intel-cn.sh --no-launch  仅安装，如果“音乐”已打开则不影响它
#   bash automix-intel-cn.sh uninstall    全部移除（会退出“音乐”）
#
# 需要：Intel Mac、macOS 26 或更高版本、Apple 命令行工具（Xcode Command Line Tools），并且 AMFI
# 已关闭（boot-arg amfi_get_out_of_my_way=1，大多数 OpenCore 黑苹果都是如此）。
# 不会修改系统卷。只有通过启动器打开时，“音乐”才会被修改。


# 遇到第一个错误或变量不存在时停止。
set -euo pipefail

# 补丁和启动器的存放位置，以及“音乐”的位置。
SUPPORT="$HOME/Library/Application Support/AutoMixEnabler"
DYLIB="$SUPPORT/AutoMixEnabler.dylib"
APP="$HOME/Applications/Music (AutoMix).app"
MUSIC=/System/Applications/Music.app

# 输出：普通消息、警告、终止脚本的错误。
say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m警告：\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31m错误：\033[0m %s\n' "$*" >&2; exit 1; }

# 正常退出“音乐”，最多等待 10 秒。
quit_music() {
  pgrep -xq Music || return 0
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 40); do pgrep -xq Music || return 0; sleep 0.25; done
  die "“音乐”没有退出。请手动退出，然后重新运行此脚本。"
}

# 卸载：退出“音乐”，删除补丁和启动器，恢复默认设置。
if [[ "${1:-}" == "uninstall" ]]; then
  quit_music
  rm -rf "$SUPPORT" "$APP"
  defaults delete com.apple.Music TransitionStyle 2>/dev/null || true
  say "已移除。“音乐”将正常打开（交叉渐入渐出/AutoMix 设置已重置）。"
  exit 0
fi

# --- 检查 -----------------------------------------------------------------
# 必须是 Intel Mac：Apple 芯片上 AutoMix 本来就能用。
[[ "$(uname -m)" == "x86_64" ]] || die "这台 Mac 不是 Intel 机型：AutoMix 本来就能用。"
# 至少 macOS 26。
[[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]] || die "AutoMix 需要 macOS 26 或更高版本。"
# 需要 Apple 命令行工具才能编译。
xcode-select -p >/dev/null 2>&1 || die "请先安装 Apple 命令行工具：xcode-select --install"
# AMFI 是否已关闭？如果没有，仅给出警告：macOS 很可能会拒绝补丁。
if ! sysctl -n kern.bootargs 2>/dev/null | grep -Eq 'amfi_get_out_of_my_way=(1|0x1)|amfi=0x80'; then
  warn "AMFI 似乎没有关闭（缺少 boot-arg amfi_get_out_of_my_way=1）。"
  warn "macOS 很可能会拒绝将补丁加载到“音乐”中。仍将继续。"
fi

# --- 编译补丁 ----------------------------------------------------
say "正在编译 AutoMixEnabler.dylib"
mkdir -p "$SUPPORT"
# 将补丁源代码写入临时文件夹。
SRC="$(mktemp -d)/AutoMixEnabler.m"
cat > "$SRC" <<'OBJC'
// 在 Intel 上重新启用“音乐”的 AutoMix。在 Intel 版本中，Apple 把 AutoMix 的开关
// （内部名称“Alchemy”）硬编码为 NO，而 MediaPlaybackCore 只允许
// Apple 内部的 Mac 使用智能过渡（变速播放器）。
// 这里只替换这些方法的返回值。
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>

// 补丁日志：脚本在这里统计 5 个限制。
static os_log_t gLog;
// 用我们的方法替换原方法，并在日志中记录是否找到。
static void Override(Class cls, SEL sel, BOOL meta, id block) {
    Method m = !cls ? NULL : meta ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel);
    if (!m) { os_log_error(gLog, "missing %{public}s", sel_getName(sel)); return; }
    method_setImplementation(m, imp_implementationWithBlock(block));
    os_log(gLog, "patched %{public}c[%{public}s %{public}s]", meta ? '+' : '-', class_getName(cls), sel_getName(sel));
}

// 加载时自动运行，在“音乐”之外不做任何事。
__attribute__((constructor)) static void Init(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Music"]) return;
    gLog = os_log_create("dev.automixenabler", "init");
    // 限制 1 和 2：播放引擎接受智能过渡，然后接受过渡。
    Class engine = NSClassFromString(@"MPCPlaybackEngine");
    Override(engine, @selector(deviceSupportsSmartTransitions), YES, ^BOOL(id s) { return YES; });
    Override(engine, @selector(deviceSupportsTransitions), YES, ^BOOL(id s) { return YES; });
    // 限制 3：“音乐”的设置将 AutoMix 视为可用。
    Override(NSClassFromString(@"MusicPlaybackPrefsModel"), @selector(hasAlchemy), NO, ^BOOL(id s) { return YES; });
    // 限制 4：播放队列将混音视为可用。
    Class queue = NSClassFromString(@"ITPlayQueueModel");
    Override(queue, @selector(mixingAvailable), NO, ^BOOL(id s) { return YES; });
    // 限制 5：如果播放器表示支持过渡，则启用混音。
    Override(queue, @selector(mixingEnabled), NO, ^BOOL(id s) {
        id player = ((id (*)(id, SEL))objc_msgSend)(s, @selector(player));
        id state = ((id (*)(id, SEL))objc_msgSend)(player, @selector(playerControlsState));
        return state ? ((BOOL (*)(id, SEL))objc_msgSend)(state, @selector(isTransitionsSupported)) : NO;
    });
}
OBJC
# 为 Intel 编译，本地签名，然后将补丁放到位。
clang -arch x86_64 -dynamiclib -fobjc-arc -O2 -framework Foundation -o "$SRC.dylib" "$SRC"
codesign -f -s - "$SRC.dylib" 2>/dev/null
mv -f "$SRC.dylib" "$DYLIB"   # 一次性替换：即使“音乐”正在使用旧文件也安全
# 删除临时文件夹。
rm -rf "$(dirname "$SRC")"

# --- “Music (AutoMix)”启动器 -------------------------------------------------
say "正在创建启动器： $APP"
# 从空应用开始，然后写入用补丁打开“音乐”的小脚本。
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cat > "$APP/Contents/MacOS/launcher" <<'SH'
#!/bin/bash
# 用补丁打开“音乐”。如果它已在没有补丁的情况下运行，则询问是否重新启动。
DYLIB="$HOME/Library/Application Support/AutoMixEnabler/AutoMixEnabler.dylib"
PID=$(pgrep -x Music | head -1)
if [[ -n "$PID" ]]; then
  # 补丁已加载：直接显示“音乐”。
  if lsof -p "$PID" 2>/dev/null | grep -q AutoMixEnabler; then open -a Music; exit 0; fi
  # 否则，在重新启动“音乐”前先询问。
  ANSWER=$(osascript -e 'button returned of (display dialog "“音乐”已打开，但未启用 AutoMix。要重新启动吗？" buttons {"以后再说","重新启动"} default button "重新启动" with title "Music (AutoMix)")' 2>/dev/null)
  [[ "$ANSWER" == "重新启动" ]] || { open -a Music; exit 0; }
  osascript -e 'tell application "Music" to quit' >/dev/null 2>&1
  for _ in $(seq 1 40); do pgrep -xq Music || break; sleep 0.25; done
fi
# 打开“音乐”并让它加载补丁。
exec /usr/bin/open -a Music --env "DYLD_INSERT_LIBRARIES=$DYLIB"
SH
# 使启动器可执行，并沿用“音乐”的图标。
chmod +x "$APP/Contents/MacOS/launcher"
cp "$MUSIC/Contents/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
# 应用信息文件（名称、图标、不在程序坞中显示图标）。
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
# 对启动器进行本地签名。
codesign -f -s - "$APP" 2>/dev/null

# --- 启用 AutoMix ----------------------------------------------------------
say "正在将过渡设置为 AutoMix"
# 启用过渡，然后选择 AutoMix (1)。
defaults write com.apple.Music TransitionsEnabled -bool true
defaults write com.apple.Music TransitionStyle -int 1

# --- 启动与验证 -----------------------------------------------------
# 使用 --no-launch 时到此为止。
if [[ "${1:-}" == "--no-launch" ]]; then
  say "已安装。请在方便时退出“音乐”，然后打开 \"Music (AutoMix)\"。"
  exit 0
fi
# “音乐”已打开：重新启动前先询问。
if pgrep -xq Music; then
  read -r -p "“音乐”已打开，需要重新启动才能加载补丁。现在重新启动吗？[Y/n] " REPLY </dev/tty || REPLY=n
  [[ "$REPLY" =~ ^[Nn] ]] && { say "完成。请退出“音乐”，然后打开 \"Music (AutoMix)\"。"; exit 0; }
  quit_music
fi
# 打开“音乐”，给它 8 秒加载补丁。
say "正在用启动器打开“音乐”"
open "$APP"
sleep 8
# 统计日志中已解除的限制：需要 5 个。
PATCHED=$(/usr/bin/log show --last 30s --predicate 'subsystem == "dev.automixenabler"' 2>/dev/null | grep -c patched || true)
if [[ "$PATCHED" -ge 5 ]]; then
  say "AutoMix 已启用（已解除 $PATCHED/5 个限制）。"
  say "请始终通过以下应用打开“音乐”：\"Music (AutoMix)\"（把它放进程序坞，替换“音乐”）。"
else
  die "“音乐”已打开，但补丁未加载 ($PATCHED/5)。很可能仍被 AMFI 阻止：请阅读此脚本顶部的说明。"
fi
