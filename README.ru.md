[Français](README.md) | [English](README.en.md) | [简体中文](README.cn.md) | [Русский](README.ru.md)

# automix-intel

> Раз ты здесь, тебе, скорее всего, будет интересен и [spatial-stereo-intel](https://github.com/myvoow/spatial-stereo-intel): он включает пространственное стерео с AirPods на Mac с Intel.

Включает AutoMix из Apple Music на Mac с Intel. Работает и на хакинтошах.

Apple отключила AutoMix в версии Музыки для Intel. Скрипт собирает небольшой патч, который включает его при открытии приложения, не трогая систему.

## Требования

- Mac с Intel, macOS 26 или новее
- Xcode Command Line Tools (`xcode-select --install`)
- Отключённый AMFI (`amfi_get_out_of_my_way=1`). **Это снижает безопасность macOS.**

## Использование

```bash
bash automix-intel-ru.sh              # устанавливает и запускает Музыку
bash automix-intel-ru.sh --no-launch  # только устанавливает
bash automix-intel-ru.sh uninstall    # удаляет всё
```

После этого всегда открывай Музыку через «Music (AutoMix)».

В меню «Музыка» > «Настройки» > «Воспроизведение» выбери для стриминга качество не выше Lossless (24 бит/48 кГц): с Hi-Res Lossless (24 бит/192 кГц) AutoMix не работает.

AutoMix проверен на хакинтоше с macOS 26.7.1.
