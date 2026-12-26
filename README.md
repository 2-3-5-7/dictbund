# DictBund

把好几本词典放在一起查：网页词典、AI 网页、AI 接口和本地 MDX 词典，一个词一次查完，每本词典一个标签页。

主要用在 Android 和 Windows 上；Linux 能编译，但暂时不打包。

## 现在能做什么（0.1）

- 四个页面：查词、词典、预设、设置。手机用底栏，电脑用左边的竖栏，图标下面都有文字。
- 一键添加内置词典：德语查词、德语查句、英德查词三组，带好预设。
- 网页词典和 AI 网页（ChatGPT、DeepSeek 等，自动填好问题）：自定义样式、去广告。
- 预设按语言、查询类型和设备自动匹配，支持启停、复制和拖动排序。
- AI 接口词典和本地 MDX/MDD 词典，可和网页词典放在同一个预设里。
- 固定浅色外观，宽屏查词时从左侧切换词典。

Linux 版暂时不能在应用里打开网页词典（Ubuntu 没有 WPE WebKit 包），会显示网址让你用浏览器打开；目前也不做 Linux 的打包。

## 在 Windows 上调试网页词典

查词后右键单击左侧的网页词典名，或在词典编辑页点「实时预览 CSS」。前者按当前词预览，点保存直接更新这本词典。后者默认查 Haus，可换词，点「应用到表单」后还要保存词典。离开预览不会自动写入。预览 AI 网页时不会自动填入或发送问题。

左侧显示网页，右侧逐条编辑 CSS，无需刷新。点「选取元素」再点网页，查看当前元素和上级元素的选择器及匹配数量。加号插入空规则，隐藏按钮会隐藏所有匹配项。可临时关掉自定义 CSS 对照效果，去广告配置仍生效。需要看完整 DOM 和计算样式时，点「开发者工具 F12」。点星形按钮只会把整理提示词、选择器和当前 CSS 复制到剪贴板，检查后可交给 AI 调整。

## AI 接口词典

在「设置 → AI 服务设置」选服务商，填入模型名称和密钥，保存。请求地址要填完整路径，支持 HTTPS 与本机回环 HTTP。服务配置存在当前设备的安全存储中，词典配置和导出文件不包含密钥。

在「词典 → 添加 → AI 接口」选择服务商，可覆盖模型、分别填写单词和句子模板。新词典默认手动发送。打开自动发送后，切到该词典才会请求模型，可能产生费用。支持 OpenAI 兼容接口（含 DeepSeek、Gemini、Ollama、自定义地址）及 Anthropic Messages。结果按可复制文本显示。

## 本地词典

在「词典 → 添加 → 本地词典」选择一本 MDX 和可选的一个或多个 MDD 文件。Windows 直接引用文件，移动端会复制到应用目录。页面内可读取词条跳转、内嵌样式、MDD 中的样式表、图片和常见音频。词条不运行脚本，不访问外网。Linux 使用纯文本显示。[dict_reader](https://pub.dev/packages/dict_reader) 暂不支持 MDX 3.0、LZO 和加密记录块。

添加完成后，到「预设」里勾选新词典并调整顺序。两类词典都使用查词栏当前选择的原词或还原结果。

## 预设匹配

每次提交查询，先去掉首尾空白。内部有空格、制表符或换行就按句子处理，否则按单词处理。AI 网页的两种问题模板也遵循这条规则。回复语言直接写在模板里。

程序在本机估计查询语言。德语、英语、法语、西班牙语、意大利语、葡萄牙语和荷兰语使用词频和字母组合，中文、日语、韩语和俄语按文字特征识别。短词、混合语言和纯汉字日文可能误判。

预设列表越靠上，优先级越高。查词页右侧只有一个匹配项时显示预设名，多个匹配项时可展开切换，手动选择只对本次有效。例如查 Gift 时，德语和英语预设都可能匹配。想让英语优先，就把英语预设拖到前面。没有匹配时，页面显示识别结果，方便调整规则。未识别语言时，只有“所有语言”可以匹配。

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

## 词形还原

查词页默认开启词形还原。输入框保留原词，悬停或长按框内的“还原”按钮可查看还原结果。点击切换到“原词”可按输入的拼写重查，不改变预设。开关对网页和 AI 词典统一生效。短语和句子保留原文。

德语和英语单词先用 Simplemma 离线词表辅助判断语言。词典收录外来词时参考词频，不能消除歧义时由预设顺序决定。还原按所选预设的语言执行，例如 Häusern → Haus、went → go。德语词表未命中时也可尝试移植自德语 Worker 的非激进规则，其他语言目前保留原词。

数据取自本地 Simplemma 2.0.0 的德英词表，软件及数据来源见 assets/lemmas/NOTICE.txt。开发时可从项目根目录执行 `python tool/build_lemmas.py <Simplemma源码目录> de en` 重建索引。运行时不依赖 Python 或 Cloudflare。

## 语言识别数据

随应用打包的 assets/languages.json.gz 由 [wordfreq 3.1.1](https://pypi.org/project/wordfreq/3.1.1/) 的词频数据生成，依照 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 授权。原始来源和署名包含在数据文件及应用的开源许可页。可用 Python 安装 wordfreq 3.1.1 和 msgpack 后运行 tool/build_language_profiles.py 重新生成。

## 致谢

- 思路来自浏览器扩展 Dictionariez（只借鉴想法，没有用它的代码）。
- 网页词典的配置格式和内置词典列表来自 Ciyue（词悦）的 DictBund 分支；MDX 解析使用 [Ciyue](https://github.com/mumu-lhl/Ciyue) 作者的 [dict_reader](https://github.com/mumu-lhl/dict_reader)（MIT）。AI 客户端由 DictBund 独立实现。

本项目代码使用 MIT 许可。
