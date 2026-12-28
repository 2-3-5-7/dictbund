# DictBund 原图

这里放 DictBund 的三张原图，都原样保存，没改过。`icon-final.png` 和 `about-detailed.png` 是按作者的描述用 ChatGPT 生成的；`ornament-flower.png` 是作者自己提供的。

| 文件 | 用在哪 |
| --- | --- |
| `icon-final.png` | App 图标（简化版），原样不翻转。由它生成：安卓自适应图标（前景、`#FAFBF8` 浅米灰背景、主题色单色版）、旧式和圆形启动图标、安卓启动画面（奶油色底）、Windows 的 `app_icon.ico`（16 到 256）、`assets/icon.png`。 |
| `ornament-flower.png` | 界面里的小装饰（橙色星芒）：空页面、关于页。原样复制成 `assets/ornament.png`，不改大小和颜色。App 图标不用它。 |
| `about-detailed.png` | 精致版，用于电脑侧栏、手机查词空白页及关于页（`assets/about.webp`，抠掉白底、缩到 640 宽）。 |

## 重新生成图标

需要 Python 3 和 Pillow。在仓库根目录：

```bash
python3 -I branding/scripts/make_subject.py branding/icon-final.png /tmp/subject.png noflip
python3 -I branding/scripts/gen_icons.py . /tmp/subject.png
```

第一步把白底抠掉、裁到书堆的边；第二步写出所有尺寸。安卓前景把书堆放在 66dp 的安全圆里，背景色 `#FAFBF8` 写在 `values/colors.xml`。本仓库不打 macOS 包。

关于页那张：

```bash
python3 -I branding/scripts/make_subject.py branding/about-detailed.png /tmp/about.png noflip
python3 -c "from PIL import Image; im=Image.open('/tmp/about.png'); s=640/max(im.size); im.resize((round(im.size[0]*s), round(im.size[1]*s)), Image.LANCZOS).save('assets/about.webp', quality=90, method=6)"
```
