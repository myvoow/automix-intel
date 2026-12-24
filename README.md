[Français](README.md) | [English](README.en.md) | [简体中文](README.cn.md) | [Русский](README.ru.md)

# automix-intel

> Si tu es ici, tu seras probablement intéressé par [spatial-stereo-intel](https://github.com/myvoow/spatial-stereo-intel), pour activer la stéréo spatialisée avec des AirPods sur Mac Intel.

**Ça fonctionne même sur le grille-pain qui me sert de MacBook Pro avec un i5-7267U.**

Active AutoMix d'Apple Music sur les Mac Intel. Marche aussi sur les Hackintosh.

Apple a désactivé AutoMix dans la version Intel de Musique : le script compile un petit correctif qui le réactive à l'ouverture de l'app, sans toucher au système.

## Il faut

- Mac Intel, macOS 26 ou plus
- Xcode Command Line Tools (`xcode-select --install`)
- AMFI désactivé (`amfi_get_out_of_my_way=1`). **Ça baisse la sécurité de macOS.**

## Utilisation

```bash
bash automix-intel-fr.sh              # installe et lance Musique
bash automix-intel-fr.sh --no-launch  # installe seulement
bash automix-intel-fr.sh uninstall    # enlève tout
```

Ensuite, ouvre toujours Musique avec « Music (AutoMix) ».

Dans Musique > Réglages > Lecture, règle la diffusion sur « Lossless (24 bits/48 kHz) » au maximum : AutoMix ne marche pas avec « Lossless haute qualité (24 bits/192 kHz) ».

AutoMix testé sur un Hackintosh avec macOS 26.7.1.
