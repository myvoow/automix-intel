[Français](README.md) | [English](README.en.md) | [简体中文](README.cn.md) | [Русский](README.ru.md)

# automix-intel

> 如果你来到这里，你可能也会对 [spatial-stereo-intel](https://github.com/myvoow/spatial-stereo-intel) 感兴趣：在 Intel Mac 上通过 AirPods 使用立体声空间化。

在 Intel Mac 上启用 Apple Music 的 AutoMix。也适用于黑苹果。

Apple 在 Intel 版“音乐”中关闭了 AutoMix：脚本会编译一个小补丁，在打开“音乐”时重新启用 AutoMix，不会修改系统文件。

## 系统要求

- Intel Mac，macOS 26 或更高版本
- Xcode Command Line Tools (`xcode-select --install`)
- 关闭 AMFI（`amfi_get_out_of_my_way=1`）。**这会降低 macOS 的安全性。**

## 使用方法

```bash
bash automix-intel-cn.sh              # 安装并打开“音乐”
bash automix-intel-cn.sh --no-launch  # 仅安装
bash automix-intel-cn.sh uninstall    # 全部移除
```

之后请始终通过“Music (AutoMix)”打开“音乐”。

在“音乐”>“设置”>“播放”中，流媒体音质最高选择“无损（24 位/48 kHz）”：AutoMix 不支持“高解析度无损（24 位/192 kHz）”。

AutoMix 已在黑苹果上测试（macOS 26.7.1）。
