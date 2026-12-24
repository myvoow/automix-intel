[Français](README.md) | [English](README.en.md) | [简体中文](README.cn.md) | [Русский](README.ru.md)

# automix-intel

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

## Пространственное стерео с AirPods (Spatialize Stereo)

Отдельный скрипт включает пространственное стерео на Mac с Intel через скрытую настройку macOS. Отключать AMFI не нужно, AutoMix тоже не требуется.

```bash
bash spatial-stereo-intel.sh            # включает
bash spatial-stereo-intel.sh uninstall  # выключает
```

Перезагрузи Mac, включи песню в AirPods и открой «Пункт управления» > «Звук».

Проверено на хакинтоше (macOS 26.7.1, AirPods Pro 1-го поколения) и на 13-дюймовом MacBook Pro 2017 года (macOS Sequoia). Обновление macOS может всё сломать.

## Благодарности

Спасибо [DBF228](https://github.com/DBF228), который нашёл, как включить пространственное стерео, и поделился со мной способом, и [Richy-Z](https://gist.github.com/Richy-Z/b4b093010c26f198d034329528e0088a) за описание скрытой настройки.
