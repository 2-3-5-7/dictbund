// The app's words in Chinese and English. Chinese is the default; English
// is used when the system language is not Chinese.

import "package:material_ui/material_ui.dart";

class Strings {
  final String lookup;
  final String dictionaries;
  final String presets;
  final String settings;
  final String searchHint;
  final String allDictionaries;
  final String presetLabel;
  final String noDictionariesTitle;
  final String noDictionariesMessage;
  final String addBuiltIns;
  final String addBuiltInsHint;
  final String addDictionary;
  final String lookupHintTitle;
  final String lookupHintMessage;
  final String presetEmptyTitle;
  final String presetEmptyMessage;
  final String openPresets;
  final String add;
  final String kindWeb;
  final String kindChat;
  final String kindApi;
  final String kindLocal;
  final String kindWebHint;
  final String kindChatHint;
  final String kindApiHint;
  final String kindLocalHint;
  final String importDictionariez;
  final String importDictionariezHint;
  final String comingSoon;
  final String Function(int dictionaries, int presets) builtInsAdded;
  final String builtInsAlreadyThere;
  final String newWebDictionary;
  final String newChatDictionary;
  final String editDictionary;
  final String name;
  final String urlTemplate;
  final String urlTemplateHelp;
  final String chatUrl;
  final String chatUrlHelp;
  final String inputSelector;
  final String inputSelectorHelp;
  final String submitSelector;
  final String submitSelectorHelp;
  final String prompt;
  final String promptHelp;
  final String sentencePrompt;
  final String sentencePromptHelp;
  final String richEditor;
  final String autoSend;
  final String autoSendHelp;
  final String css;
  final String cssHelp;
  final String spaceReplacement;
  final String spaceReplacementHelp;
  final String adBlock;
  final String adBlockHelp;
  final String autoDark;
  final String autoDarkHelp;
  final String advanced;
  final String save;
  final String cancel;
  final String delete;
  final String Function(String name) deleteDictionaryQuestion;
  final String deleteDictionaryNote;
  final String nameMissing;
  final String urlNotHttp;
  final String urlNoPlaceholder;
  final String inputSelectorMissing;
  final String importTitle;
  final String importPasteHint;
  final String chooseFile;
  final String importAction;
  final String Function(int added, int skipped) imported;
  final String importNothing;
  final String importFailed;
  final String noPresetsTitle;
  final String noPresetsMessage;
  final String newPreset;
  final String editPreset;
  final String currentPreset;
  final String usePreset;
  final String autoSwitch;
  final String autoSwitchHelp;
  final String textKindAny;
  final String textKindWord;
  final String textKindSentence;
  final String language;
  final String languageHelp;
  final String presetDictionaries;
  final String presetDictionariesHelp;
  final String Function(int count) dictionaryCount;
  final String Function(String name) deletePresetQuestion;
  final String appearance;
  final String appearanceSystem;
  final String appearanceLight;
  final String appearanceDark;
  final String studyLanguage;
  final String studyLanguageHelp;
  final String about;
  final String aboutTagline;
  final String aboutInspiration;
  final String aboutCiyue;
  final String licenses;
  final String version;
  final String linuxNoWebView;
  final String openInBrowserHint;
  final String notYet;
  final String chatFilling;
  final String chatFilled;
  final String chatNoInput;
  final String chatFillFailed;
  final String chatSending;
  final String chatSent;
  final String chatSend;
  final String chatRestart;
  final String disabled;

  const Strings({
    required this.lookup,
    required this.dictionaries,
    required this.presets,
    required this.settings,
    required this.searchHint,
    required this.allDictionaries,
    required this.presetLabel,
    required this.noDictionariesTitle,
    required this.noDictionariesMessage,
    required this.addBuiltIns,
    required this.addBuiltInsHint,
    required this.addDictionary,
    required this.lookupHintTitle,
    required this.lookupHintMessage,
    required this.presetEmptyTitle,
    required this.presetEmptyMessage,
    required this.openPresets,
    required this.add,
    required this.kindWeb,
    required this.kindChat,
    required this.kindApi,
    required this.kindLocal,
    required this.kindWebHint,
    required this.kindChatHint,
    required this.kindApiHint,
    required this.kindLocalHint,
    required this.importDictionariez,
    required this.importDictionariezHint,
    required this.comingSoon,
    required this.builtInsAdded,
    required this.builtInsAlreadyThere,
    required this.newWebDictionary,
    required this.newChatDictionary,
    required this.editDictionary,
    required this.name,
    required this.urlTemplate,
    required this.urlTemplateHelp,
    required this.chatUrl,
    required this.chatUrlHelp,
    required this.inputSelector,
    required this.inputSelectorHelp,
    required this.submitSelector,
    required this.submitSelectorHelp,
    required this.prompt,
    required this.promptHelp,
    required this.sentencePrompt,
    required this.sentencePromptHelp,
    required this.richEditor,
    required this.autoSend,
    required this.autoSendHelp,
    required this.css,
    required this.cssHelp,
    required this.spaceReplacement,
    required this.spaceReplacementHelp,
    required this.adBlock,
    required this.adBlockHelp,
    required this.autoDark,
    required this.autoDarkHelp,
    required this.advanced,
    required this.save,
    required this.cancel,
    required this.delete,
    required this.deleteDictionaryQuestion,
    required this.deleteDictionaryNote,
    required this.nameMissing,
    required this.urlNotHttp,
    required this.urlNoPlaceholder,
    required this.inputSelectorMissing,
    required this.importTitle,
    required this.importPasteHint,
    required this.chooseFile,
    required this.importAction,
    required this.imported,
    required this.importNothing,
    required this.importFailed,
    required this.noPresetsTitle,
    required this.noPresetsMessage,
    required this.newPreset,
    required this.editPreset,
    required this.currentPreset,
    required this.usePreset,
    required this.autoSwitch,
    required this.autoSwitchHelp,
    required this.textKindAny,
    required this.textKindWord,
    required this.textKindSentence,
    required this.language,
    required this.languageHelp,
    required this.presetDictionaries,
    required this.presetDictionariesHelp,
    required this.dictionaryCount,
    required this.deletePresetQuestion,
    required this.appearance,
    required this.appearanceSystem,
    required this.appearanceLight,
    required this.appearanceDark,
    required this.studyLanguage,
    required this.studyLanguageHelp,
    required this.about,
    required this.aboutTagline,
    required this.aboutInspiration,
    required this.aboutCiyue,
    required this.licenses,
    required this.version,
    required this.linuxNoWebView,
    required this.openInBrowserHint,
    required this.notYet,
    required this.chatFilling,
    required this.chatFilled,
    required this.chatNoInput,
    required this.chatFillFailed,
    required this.chatSending,
    required this.chatSent,
    required this.chatSend,
    required this.chatRestart,
    required this.disabled,
  });

  static Strings of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == "zh" ? zh : en;

  static final zh = Strings(
    lookup: "查词",
    dictionaries: "词典",
    presets: "预设",
    settings: "设置",
    searchHint: "输入单词或句子",
    allDictionaries: "全部词典",
    presetLabel: "预设",
    noDictionariesTitle: "还没有词典",
    noDictionariesMessage: "先加一组内置词典就能查了：德语查词、德语查句和英德查词，都配好了预设。",
    addBuiltIns: "添加内置词典",
    addBuiltInsHint: "德语、英德的网页词典和 AI 网页，外加 3 个预设",
    addDictionary: "添加词典",
    lookupHintTitle: "想查点什么？",
    lookupHintMessage: "在上面输入单词或句子，按回车。每个词典一个标签页。",
    presetEmptyTitle: "这个预设里没有可用的词典",
    presetEmptyMessage: "去预设页给它勾几个词典，或者换一个预设。",
    openPresets: "打开预设",
    add: "添加",
    kindWeb: "网页词典",
    kindChat: "AI 网页",
    kindApi: "AI 接口",
    kindLocal: "本地词典",
    kindWebHint: "在线查词网站，比如 Duden、DWDS",
    kindChatHint: "ChatGPT、DeepSeek 这类聊天网页，自动填好问题",
    kindApiHint: "用自己的 API 密钥直接问 AI",
    kindLocalHint: "MDX 词典文件",
    importDictionariez: "从 Dictionariez 导入",
    importDictionariezHint: "粘贴或选择导出的 JSON",
    comingSoon: "后面的版本会加",
    builtInsAdded: (d, p) => "加了 $d 个词典、$p 个预设",
    builtInsAlreadyThere: "内置词典都已经在了",
    newWebDictionary: "新建网页词典",
    newChatDictionary: "新建 AI 网页",
    editDictionary: "编辑词典",
    name: "名字",
    urlTemplate: "查词网址",
    urlTemplateHelp: "用 <word> 代表要查的词，比如 https://www.dwds.de/wb/<word>",
    chatUrl: "聊天网页地址",
    chatUrlHelp: "打开就能直接提问的页面，比如 https://chat.deepseek.com/",
    inputSelector: "输入框",
    inputSelectorHelp: "输入框的 CSS 选择器，比如 textarea",
    submitSelector: "发送按钮",
    submitSelectorHelp: "发送按钮的 CSS 选择器；留空就按回车发送",
    prompt: "问题模板",
    promptHelp: "用 <word> 代表要查的词，<language> 代表学习语言",
    sentencePrompt: "句子用的问题模板",
    sentencePromptHelp: "查整句时用这个；留空就用上面那个",
    richEditor: "富文本输入框",
    autoSend: "填好后自动发送",
    autoSendHelp: "关掉的话，填好后点一下“发送”才问",
    css: "页面样式（CSS）",
    cssHelp: "加在页面上的 CSS，用来隐藏顶栏、调字号等",
    spaceReplacement: "空格换成",
    spaceReplacementHelp: "有的网站要把空格换成 + 或 -；留空就照常编码",
    adBlock: "去广告",
    adBlockHelp: "挡掉常见广告网络的请求，并隐藏广告位",
    autoDark: "深色模式下自动变暗",
    autoDarkHelp: "网页自己没有深色样式时，让它跟着变暗",
    advanced: "更多设置",
    save: "保存",
    cancel: "取消",
    delete: "删除",
    deleteDictionaryQuestion: (name) => "删除“$name”？",
    deleteDictionaryNote: "它也会从所有预设里去掉。",
    nameMissing: "起个名字",
    urlNotHttp: "网址要以 http:// 或 https:// 开头",
    urlNoPlaceholder: "网址里要有 <word>",
    inputSelectorMissing: "填一下输入框的选择器",
    importTitle: "从 Dictionariez 导入",
    importPasteHint: "把 Dictionariez 导出的 JSON 粘贴到这里",
    chooseFile: "选择文件",
    importAction: "导入",
    imported: (a, s) => s == 0 ? "导入了 $a 个词典" : "导入了 $a 个，跳过 $s 个（重名或不完整）",
    importNothing: "没有可以导入的词典",
    importFailed: "读不懂这段内容，确认是 Dictionariez 导出的 JSON",
    noPresetsTitle: "还没有预设",
    noPresetsMessage: "预设是一组按顺序排好的词典。查词时选一个预设，就只看这几个；也可以让它按单词或句子自动切换。",
    newPreset: "新建预设",
    editPreset: "编辑预设",
    currentPreset: "正在用",
    usePreset: "使用",
    autoSwitch: "自动切换",
    autoSwitchHelp: "查的内容符合下面的条件时，自动换到这个预设",
    textKindAny: "都行",
    textKindWord: "单词",
    textKindSentence: "句子",
    language: "语言",
    languageHelp: "只在学习语言是这个时切换；留空表示都行",
    presetDictionaries: "词典和顺序",
    presetDictionariesHelp: "勾选要用的词典，拖动调整标签页顺序",
    dictionaryCount: (n) => "$n 个词典",
    deletePresetQuestion: (name) => "删除预设“$name”？",
    appearance: "外观",
    appearanceSystem: "跟随系统",
    appearanceLight: "浅色",
    appearanceDark: "深色",
    studyLanguage: "学习语言",
    studyLanguageHelp: "语言代码，比如 de、en、fr；用于自动切换预设和问题模板",
    about: "关于",
    aboutTagline: "把好几本词典放在一起查",
    aboutInspiration: "灵感来自 Dictionariez",
    aboutCiyue: "MDX 解析和 AI 接口代码来自 Ciyue（词悦），MIT 许可",
    licenses: "开源许可",
    version: "版本",
    linuxNoWebView: "Linux 版暂时还不能在应用里打开网页词典。",
    openInBrowserHint: "可以先复制下面的网址，用浏览器打开：",
    notYet: "这类词典后面的版本会支持。",
    chatFilling: "正在打开页面、填问题…",
    chatFilled: "问题已填好，点“发送”就问",
    chatNoInput: "没找到输入框，可能需要先登录",
    chatFillFailed: "没填进去，可以手动粘贴后点“发送”",
    chatSending: "正在发送…",
    chatSent: "已发送",
    chatSend: "发送",
    chatRestart: "重新开始",
    disabled: "已停用",
  );

  static final en = Strings(
    lookup: "Look up",
    dictionaries: "Dictionaries",
    presets: "Presets",
    settings: "Settings",
    searchHint: "Type a word or a sentence",
    allDictionaries: "All dictionaries",
    presetLabel: "Preset",
    noDictionariesTitle: "No dictionaries yet",
    noDictionariesMessage: "Add the built-in set to start: German words, German sentences and English to German, with presets ready.",
    addBuiltIns: "Add built-in dictionaries",
    addBuiltInsHint: "German and English–German web dictionaries and AI pages, plus 3 presets",
    addDictionary: "Add a dictionary",
    lookupHintTitle: "What would you like to look up?",
    lookupHintMessage: "Type a word or sentence above and press Enter. Each dictionary gets a tab.",
    presetEmptyTitle: "This preset has no dictionaries to show",
    presetEmptyMessage:
        "Tick some dictionaries for it on Presets, or pick another preset.",
    openPresets: "Open Presets",
    add: "Add",
    kindWeb: "Web dictionary",
    kindChat: "AI chat page",
    kindApi: "AI API",
    kindLocal: "Local dictionary",
    kindWebHint: "An online dictionary site, like Duden or DWDS",
    kindChatHint:
        "A chat page like ChatGPT or DeepSeek, with the question filled in",
    kindApiHint: "Ask an AI directly with your own API key",
    kindLocalHint: "MDX dictionary files",
    importDictionariez: "Import from Dictionariez",
    importDictionariezHint: "Paste or choose its exported JSON",
    comingSoon: "Coming in a later version",
    builtInsAdded: (d, p) => "Added $d dictionaries and $p presets",
    builtInsAlreadyThere: "The built-in dictionaries are all here already",
    newWebDictionary: "New web dictionary",
    newChatDictionary: "New AI chat page",
    editDictionary: "Edit dictionary",
    name: "Name",
    urlTemplate: "Lookup address",
    urlTemplateHelp:
        "<word> stands for the word, as in https://www.dwds.de/wb/<word>",
    chatUrl: "Chat page address",
    chatUrlHelp:
        "A page where you can ask right away, like https://chat.deepseek.com/",
    inputSelector: "Input box",
    inputSelectorHelp: "CSS selector of the input box, like textarea",
    submitSelector: "Send button",
    submitSelectorHelp: "CSS selector of the send button; empty presses Enter",
    prompt: "Question",
    promptHelp: "<word> stands for the word, <language> for the study language",
    sentencePrompt: "Question for sentences",
    sentencePromptHelp: "Used for whole sentences; empty uses the one above",
    richEditor: "Rich text input box",
    autoSend: "Send once filled in",
    autoSendHelp: "When off, press Send to ask",
    css: "Page style (CSS)",
    cssHelp: "CSS added to the page, to hide headers or change sizes",
    spaceReplacement: "Replace spaces with",
    spaceReplacementHelp:
        "Some sites want + or - for spaces; empty encodes them",
    adBlock: "Block ads",
    adBlockHelp: "Blocks requests to common ad networks and hides ad slots",
    autoDark: "Darken in dark mode",
    autoDarkHelp: "Darkens pages that have no dark style of their own",
    advanced: "More settings",
    save: "Save",
    cancel: "Cancel",
    delete: "Delete",
    deleteDictionaryQuestion: (name) => "Delete “$name”?",
    deleteDictionaryNote: "It is removed from every preset too.",
    nameMissing: "Give it a name",
    urlNotHttp: "The address starts with http:// or https://",
    urlNoPlaceholder: "The address needs <word>",
    inputSelectorMissing: "Fill in the input box selector",
    importTitle: "Import from Dictionariez",
    importPasteHint: "Paste the JSON exported from Dictionariez here",
    chooseFile: "Choose file",
    importAction: "Import",
    imported: (a, s) => s == 0
        ? "Imported $a dictionaries"
        : "Imported $a, skipped $s (same name or incomplete)",
    importNothing: "Nothing to import",
    importFailed: "That isn't JSON exported from Dictionariez",
    noPresetsTitle: "No presets yet",
    noPresetsMessage: "A preset is a set of dictionaries in order. Pick one when looking up to see just those, or let it switch by itself for words or sentences.",
    newPreset: "New preset",
    editPreset: "Edit preset",
    currentPreset: "In use",
    usePreset: "Use",
    autoSwitch: "Switch automatically",
    autoSwitchHelp:
        "Switch to this preset when a lookup fits the conditions below",
    textKindAny: "Any",
    textKindWord: "Words",
    textKindSentence: "Sentences",
    language: "Language",
    languageHelp: "Only when the study language is this one; empty fits all",
    presetDictionaries: "Dictionaries and order",
    presetDictionariesHelp:
        "Tick the dictionaries to use, drag to order the tabs",
    dictionaryCount: (n) => n == 1 ? "1 dictionary" : "$n dictionaries",
    deletePresetQuestion: (name) => "Delete the preset “$name”?",
    appearance: "Appearance",
    appearanceSystem: "System",
    appearanceLight: "Light",
    appearanceDark: "Dark",
    studyLanguage: "Study language",
    studyLanguageHelp:
        "A language code like de, en or fr; used by presets and questions",
    about: "About",
    aboutTagline: "Many dictionaries, one lookup",
    aboutInspiration: "Inspired by Dictionariez",
    aboutCiyue:
        "MDX parsing and AI API code come from Ciyue, under the MIT license",
    licenses: "Open source licenses",
    version: "Version",
    linuxNoWebView:
        "The Linux version can't open web dictionaries inside the app yet.",
    openInBrowserHint: "Copy this address and open it in a browser for now:",
    notYet: "This kind of dictionary comes in a later version.",
    chatFilling: "Opening the page and filling in the question…",
    chatFilled: "Question filled in, press Send to ask",
    chatNoInput: "No input box found; you may need to sign in first",
    chatFillFailed: "Couldn't fill it in; paste it yourself and press Send",
    chatSending: "Sending…",
    chatSent: "Sent",
    chatSend: "Send",
    chatRestart: "Start over",
    disabled: "Off",
  );
}
