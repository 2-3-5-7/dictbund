# 给 AI 的说明

动手前先读这份。用中文回复，写得简单直接。

DictBund 是 Flutter 应用，主要用在 Windows 和 Android（手机、平板）上，把网页词典、AI 网页词典、AI API 词典和本地 MDX 词典放在一起查。

| 想了解 | 看哪里 |
| --- | --- |
| 功能怎么用、怎么构建 | [README.md](README.md) |
| 做到哪一步、各功能怎么实现 | [docs/progress.md](docs/progress.md) |
| Android 选字查词按钮的做法和坑 | [docs/android-lookup.md](docs/android-lookup.md) |
| 签名打包 | [docs/signing.md](docs/signing.md) |
| 动工前的旧计划，已过时 | [docs/plan.md](docs/plan.md) |

代码在 `lib/`：`data` 存取和纯逻辑，`state` Riverpod 状态，`ui` 界面，`web` 网页词典，`platform` 系统接口。原生代码在 `windows/runner/` 和 `android/app/src/main/`。

## 做事的原则

- **各设备尽量一致**：Windows、手机、平板用同一套界面和配置，少为某个平台做特殊处理。
- **不写旧配置的兼容代码**：格式变了，就给用户一份转换好的新配置文件。
- **每次交付新版本都改版本号**：`pubspec.yaml` 和 `lib/app_version.dart` 的 `appVersion` 要一致，并在 [CHANGELOG.md](CHANGELOG.md) 最上面写这一版改了什么（用中文，应用的「更新与关于」会显示）。加功能，中间一位加一；只修问题，最后一位加一；`+` 后面的构建号每次都加一。
- **改完要通过** `dart format`、`flutter analyze` 和 `flutter test`，命令见 README。
- **推送到 `main` 就等于发布**：检查和测试通过后，GitHub 会自动打包并替换固定的下载位置，手机上就能更新到。
- **打包时带进新的安卓或 Windows 系统库**，要把许可原文补进 `assets/native_licenses.txt`；Dart 包的许可 Flutter 会自动收集。
- **提交和推送前先问用户**。API 密钥、GitHub 令牌和签名文件不能进仓库、日志或导出文件。
- 实现方式或踩过的坑有变化时，同时更新对应的文档。

## 改网页词典的 CSS

**最低要支持 Chrome 114 内核**（华为平板的 WebView）。浏览器不认识的写法不会报错，只会没有效果，所以在新内核上看着正常不代表平板上也正常。

整份 CSS 用这个外壳，条件换成该网站词条页才有的元素：

```css
/* 最低支持 Chrome 114：不用 @scope；标签名开头的选择器前加 & */
:where(html:has(#inner-content > article)) {
  /* 标签名开头，前面必须加 & */
  & body,
  & header#top {
    padding: 0 !important;
  }

  /* 以 . # [ : * 开头，不用加 & */
  .headline,
  [id^="ad_"] {
    display: none !important;
  }

  /* html 本身 */
  &:root {
    scroll-padding-top: 0 !important;
  }
}
```

- 不要去掉外壳：它保证登录页和人机验证页不被误藏。`:where()` 让外壳不增加优先级。
- 不要用 `@scope`（要 Chrome 118），也不要省略标签名前的 `& `（要 Chrome 120）。
- 用其他较新的写法前，先查它从哪个 Chrome 版本开始支持，超过 114 就换一种。已在用的：`:where()` 88、`:has()` 105、嵌套 112。
- 保留开头那行注释，每条规则也留简短的中文注释：CSS 调试页会显示它，正常查词时自动去掉。
- **同一网站的几本词典要一起改**：有的网站在配置里不止一本（如德英和英德），各存一份 CSS。改了一本，就把同网站的其他几本也改成一样的，除非页面结构确实不同；改完核对每一本都换了。不是每个网站都有反向词典，没有就不用管。
- 藏弹窗层时留意登录窗：它常和推广弹窗在同一层，整层藏掉后按钮点了就像没反应。用 `:not(…:has(登录窗))` 放行。
- 手机上左右被切掉，多半是原站给窄屏加了负的外边距，超出了屏幕。比较 `document.documentElement` 的 `scrollWidth` 和 `clientWidth` 就能看出来。

### 排查“没有隐藏”

1. 请用户在 DictBund 设置里打开「WebView 远程调试」。Windows 连 `127.0.0.1:9222`（重启后生效）；Android 先查 `adb shell "grep webview_devtools /proc/net/unix"`，再用 `adb forward` 转发。
2. 看 `/json/version` 里的 Chrome 版本。
3. 在页面里看 `document.getElementById("dictbund-css").sheet.cssRules.length`。是 0 说明整份没被识别，先查外壳写法；不是 0 再查选择器是否还对得上网页。
4. 临时改页面上的样式来试，网页一重新加载就会消失（过人机验证后也会重新加载）；直接改 `#dictbund-css` 的内容，页面一有变化也会被恢复，要先执行 `window["dictbund-css"].disconnect()`。改好后要存进 DictBund 的词典设置才会一直有效；CSS 在用户的配置里，不在这个仓库里。
5. 遇到登录或人机验证，请用户自己操作。

### 华为平板的内核

华为平板 M6（SCM-W09，鸿蒙 2）自带的内核是 Chrome 92，把华为 WebView（`com.huawei.webview`）升级到 15.0.4.326 后是 Chrome 114。系统只认华为签名，谷歌的 WebView 装上了也不能启用（`Incorrect signature`）。查看当前用的是哪个：`adb shell dumpsys webviewupdate`。

## 常见的坑

**网页和 WebView**
- **不要让 WebView 换位置**：它在控件树里的位置一变就会重建并重新加载，用户填到一半的内容会丢。以前登录 AI 网页时每隔十几秒刷新，就是提示条出现造成的（填词脚本等 15 秒后报告 `noInput`）；现在用 `BannerAbove` 固定网页的位置。
- **半屏弹窗往下拖时像叠了两层**：其实只有一个窗口。Flutter 显示网页时改在 `FlutterImageView` 上画，原来的 `FlutterTextureView` 停在最后一帧，窗口透明就露出来。`PopupLookupActivity` 在换层后把旧的那层设为全透明，换回来时再恢复。
- **Android 15 全面屏**：嵌入的 WebView 会多算一次状态栏高度，网页顶部出现空白，已在 `BaseDictBundActivity` 里去掉。

**Android**
- **状态栏发灰**：Flutter 启动时默认盖一层半透明灰，`main.dart` 里已设为透明。
- **小米会冻结后台应用**，还有浏览器取不到选中的字等问题，见 [docs/android-lookup.md](docs/android-lookup.md)。

**数据**
- 半屏弹窗和主应用会写同一份文件，存取都要走 `lib/data/json_store.dart`，不要另外直接写。

## 界面规范

- **Windows 字号只用偶数（10 到 24）**：150% 缩放下正好对应整数像素，否则横画发虚。分段按钮等控件要继承主题的 `textStyle`，不要用裸 `TextStyle`，会丢掉字体。
- **移动端**：AI 正文默认 `15px`，可以按 `1px` 调。
- **字体**：各系统共用 `latinFont` 和 `fallbackFonts`。英文用已安装的 `Roboto`（思源的英文笔画偏细，显得发虚），没有时用 `Segoe UI`；中文用 `Noto Sans CJK SC`，没有时用 `Microsoft YaHei UI`；代码和 JSON 用 `Consolas` / `JetBrains Mono` / `monospace`。列表文字去掉了 Material 额外加的字距。不打包中文字体，启动时检查 Windows 上缺不缺这两款，缺了就提示（`windows_fonts.dart`）。Android 用系统自带的字体：小米是 Roboto 和 Noto Sans CJK，华为是 HarmonyOS Sans。
