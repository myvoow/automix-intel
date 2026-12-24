[Français](README.md) | [English](README.en.md) | [简体中文](README.cn.md) | [Русский](README.ru.md)

# automix-intel

Enables Apple Music's AutoMix on Intel Macs. Also works on Hackintoshes.

Apple turned off AutoMix in the Intel version of Music. This script builds a small patch that turns it back on when the app opens, without touching the system.

## Requirements

- Intel Mac, macOS 26 or later
- Xcode Command Line Tools (`xcode-select --install`)
- AMFI disabled (`amfi_get_out_of_my_way=1`). **This lowers macOS security.**

## Usage

```bash
bash automix-intel-en.sh              # installs and launches Music
bash automix-intel-en.sh --no-launch  # installs only
bash automix-intel-en.sh uninstall    # removes everything
```

From now on, always open Music with "Music (AutoMix)".

In Music > Settings > Playback, set streaming to "Lossless (24-bit/48 kHz)" at most: AutoMix does not work with "Hi-Res Lossless (24-bit/192 kHz)".

AutoMix tested on a Hackintosh with macOS 26.7.1.

## Spatialize Stereo with AirPods

A separate script turns on Spatialize Stereo on Intel Macs, using a hidden macOS setting. You don't need to disable AMFI, and it works without AutoMix.

```bash
bash spatial-stereo-intel.sh            # turns it on
bash spatial-stereo-intel.sh uninstall  # turns it off
```

Restart your Mac, play a song with your AirPods, then open Control Center > Sound.

Tested on a Hackintosh (macOS 26.7.1, 1st generation AirPods Pro) and on a 13-inch 2017 MacBook Pro (macOS Sequoia). A macOS update may break it.

## Thanks

Thanks to [DBF228](https://github.com/DBF228), who found out how to turn on Spatialize Stereo and shared the method with me, and to [Richy-Z](https://gist.github.com/Richy-Z/b4b093010c26f198d034329528e0088a), who documented the hidden setting.
