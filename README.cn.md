[Français](README.md) | [English](README.en.md) | [简体中文](README.cn.md) | [Русский](README.ru.md)

# automix-intel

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

## AirPods 立体声空间化（Spatialize Stereo）

另有一个独立脚本，通过 macOS 的隐藏设置在 Intel Mac 上启用立体声空间化。不需要关闭 AMFI，也不依赖 AutoMix。

```bash
bash spatial-stereo-intel.sh            # 启用
bash spatial-stereo-intel.sh uninstall  # 停用
```

重新启动 Mac，用 AirPods 播放一首歌，然后打开“控制中心”>“声音”。

已在黑苹果（macOS 26.7.1，AirPods Pro 第一代）和 2017 年 13 英寸 MacBook Pro（macOS Sequoia）上测试。macOS 更新后可能会失效。

## 致谢

感谢 [DBF228](https://github.com/DBF228) 找到启用立体声空间化的方法并分享给我，也感谢 [Richy-Z](https://gist.github.com/Richy-Z/b4b093010c26f198d034329528e0088a) 记录了这个隐藏设置。
