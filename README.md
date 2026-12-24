[Français](README.md) | [English](README.en.md) | [简体中文](README.cn.md) | [Русский](README.ru.md)

# automix-intel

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

## Stéréo spatialisée avec des AirPods

Un script à part active la stéréo spatialisée sur Mac Intel, avec un réglage caché de macOS. Pas besoin de désactiver AMFI, et ça marche sans AutoMix.

```bash
bash spatial-stereo-intel.sh            # active
bash spatial-stereo-intel.sh uninstall  # désactive
```

Redémarre le Mac, lance un morceau avec tes AirPods, puis ouvre Centre de contrôle > Son.

Testé sur un Hackintosh (macOS 26.7.1, AirPods Pro 1re génération) et sur un MacBook Pro 13 pouces 2017 (macOS Sequoia). Une mise à jour de macOS peut casser l'astuce.

## Merci

Merci à [DBF228](https://github.com/DBF228), qui a trouvé comment activer la stéréo spatialisée et m'a partagé la méthode, et à [Richy-Z](https://gist.github.com/Richy-Z/b4b093010c26f198d034329528e0088a), qui a documenté le réglage caché.
