# DictBund

把好几本词典放在一起查：网页词典、AI 网页、AI 接口和本地 MDX 词典，一个词一次查完，每本词典一个标签页。

主要用在 Android 和 Windows 上；Linux 能编译，但暂时不打包。

## 现在能做什么（0.1，第一步）

- 四个页面：查词、词典、预设、设置。手机用底栏，电脑用左边的竖栏，图标下面都有文字。
- 一键添加内置词典：德语查词、德语查句、英德查词三组，带好预设。
- 网页词典和 AI 网页（ChatGPT、DeepSeek 等，自动填好问题）：自定义样式、去广告。
- 预设：一组排好顺序的词典；可以按单词或句子自动切换。
- 从 Dictionariez 导入词典配置。
- 浅色和深色外观。

Linux 版暂时不能在应用里打开网页词典（Ubuntu 没有 WPE WebKit 包），会显示网址让你用浏览器打开；目前也不做 Linux 的打包。

后面的步骤：AI 接口、本地 MDX 词典、备份和同步。

## 构建

需要 Flutter 3.50.3。

```bash
flutter pub get
flutter test
flutter build apk        # Android
flutter build windows    # Windows
flutter build linux      # Linux
```

每次推送，GitHub Actions 会打出安卓（64 位 ARM）和 Windows 的测试包（`dictbund-<平台>-run<编号>`）。

## 图标

原图在 `branding/`，重新生成图标见 `branding/README.md`。

## 致谢

- 思路来自浏览器扩展 Dictionariez（只借鉴想法，没有用它的代码）。
- 网页词典的配置格式和内置词典列表来自 Ciyue（词悦）的 DictBund 分支；以后的 MDX 解析和 AI 接口代码也来自 [Ciyue](https://github.com/mumu-lhl/Ciyue)，MIT 许可。

本项目使用 MIT 许可。
