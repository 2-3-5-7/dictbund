// The app's words in Chinese and English. Chinese is the default; English
// is used when the system language is not Chinese.

import "package:dictbund/data/library.dart";
import "package:material_ui/material_ui.dart";

class Strings {
  final String lookup;
  final String dictionaries;
  final String presets;
  final String settings;
  final String baseForm;
  final String lemmaOn;
  final String lemmaOff;
  final String searchHint;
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
  final String apiSettings;
  final String service;
  final String defaultService;
  final String setDefault;
  final String apiUrl;
  final String endpointHelp;
  final String apiModel;
  final String modelOptional;
  final String apiKey;
  final String keyHint;
  final String apiCheck;
  final String apiSetup;
  final String apiSend;
  final String apiAuto;
  final String apiCost;
  final String apiNetwork;
  final String apiResponse;
  final String apiStorage;
  final String apiReset;
  final String tryAgain;
  final String chooseMdx;
  final String chooseMdd;
  final String mdxHint;
  final String mdxInvalid;
  final String mdxPick;
  final String mdxMissing;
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
  final String cssPreview;
  final String cssPick;
  final String cssLive;
  final String cssOriginal;
  final String cssPicking;
  final String cssTip;
  final String cssElements;
  final String cssInsert;
  final String cssHide;
  final String cssCopy;
  final String cssCopied;
  final String cssAiPrompt;
  final String cssError;
  final String cssDevTools;
  final String cssApply;
  final String cssHelp;
  final String adBlock;
  final String adBlockHelp;
  final String save;
  final String cancel;
  final String delete;
  final String Function(String name) deleteDictionaryQuestion;
  final String deleteDictionaryNote;
  final String nameMissing;
  final String urlNotHttp;
  final String urlNoPlaceholder;
  final String inputSelectorMissing;
  final String noPresetsTitle;
  final String noPresetsMessage;
  final String enabledPreset;
  final String copyPreset;
  final String copySuffix;
  final String priorityHint;
  final String noMatch;
  final String unknownLanguage;
  final String device;
  final String allDevices;
  final String mobile;
  final String desktop;
  final String inputKind;
  final String newPreset;
  final String editPreset;
  final String textKindAny;
  final String textKindWord;
  final String textKindSentence;
  final String language;
  final String languageHelp;
  final String presetDictionaries;
  final String presetDictionariesHelp;
  final String Function(int count) dictionaryCount;
  final String Function(String name) deletePresetQuestion;
  final String about;
  final String aboutTagline;
  final String aboutInspiration;
  final String aboutCiyue;
  final String licenses;
  final String version;
  final String linuxNoWebView;
  final String openInBrowserHint;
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
    required this.baseForm,
    required this.lemmaOn,
    required this.lemmaOff,
    required this.searchHint,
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
    required this.apiSettings,
    required this.service,
    required this.defaultService,
    required this.setDefault,
    required this.apiUrl,
    required this.endpointHelp,
    required this.apiModel,
    required this.modelOptional,
    required this.apiKey,
    required this.keyHint,
    required this.apiCheck,
    required this.apiSetup,
    required this.apiSend,
    required this.apiAuto,
    required this.apiCost,
    required this.apiNetwork,
    required this.apiResponse,
    required this.apiStorage,
    required this.apiReset,
    required this.tryAgain,
    required this.chooseMdx,
    required this.chooseMdd,
    required this.mdxHint,
    required this.mdxInvalid,
    required this.mdxPick,
    required this.mdxMissing,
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
    required this.cssPreview,
    required this.cssPick,
    required this.cssLive,
    required this.cssOriginal,
    required this.cssPicking,
    required this.cssTip,
    required this.cssElements,
    required this.cssInsert,
    required this.cssHide,
    required this.cssCopy,
    required this.cssCopied,
    required this.cssAiPrompt,
    required this.cssError,
    required this.cssDevTools,
    required this.cssApply,
    required this.cssHelp,
    required this.adBlock,
    required this.adBlockHelp,
    required this.save,
    required this.cancel,
    required this.delete,
    required this.deleteDictionaryQuestion,
    required this.deleteDictionaryNote,
    required this.nameMissing,
    required this.urlNotHttp,
    required this.urlNoPlaceholder,
    required this.inputSelectorMissing,
    required this.noPresetsTitle,
    required this.noPresetsMessage,
    required this.enabledPreset,
    required this.copyPreset,
    required this.copySuffix,
    required this.priorityHint,
    required this.noMatch,
    required this.unknownLanguage,
    required this.device,
    required this.allDevices,
    required this.mobile,
    required this.desktop,
    required this.inputKind,
    required this.newPreset,
    required this.editPreset,
    required this.textKindAny,
    required this.textKindWord,
    required this.textKindSentence,
    required this.language,
    required this.languageHelp,
    required this.presetDictionaries,
    required this.presetDictionariesHelp,
    required this.dictionaryCount,
    required this.deletePresetQuestion,
    required this.about,
    required this.aboutTagline,
    required this.aboutInspiration,
    required this.aboutCiyue,
    required this.licenses,
    required this.version,
    required this.linuxNoWebView,
    required this.openInBrowserHint,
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
    baseForm: "词形还原",
    lemmaOn: "还原",
    lemmaOff: "原词",
    lookup: "查词",
    dictionaries: "词典",
    presets: "预设",
    settings: "设置",
    searchHint: "输入单词或句子",
    presetLabel: "预设",
    noDictionariesTitle: "还没有词典",
    noDictionariesMessage: "先加一组内置词典就能查了：德语查词、德语查句和英德查词，都配好了预设。",
    addBuiltIns: "添加内置词典",
    addBuiltInsHint: "德语、英德的网页词典和 AI 网页，外加 3 个预设",
    addDictionary: "添加词典",
    lookupHintTitle: "想查点什么？",
    lookupHintMessage: "输入单词或句子，按回车自动匹配预设。",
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
    apiSettings: "AI 服务设置",
    service: "服务商",
    defaultService: "跟随默认服务",
    setDefault: "设为默认服务",
    apiUrl: "完整请求地址",
    endpointHelp: "使用 HTTPS，或本机 HTTP。更换服务地址后请重新填写密钥。",
    apiModel: "模型名称",
    modelOptional: "模型名称（留空使用服务默认值）",
    apiKey: "API 密钥",
    keyHint: "仅保存在本机，所有使用这个服务的词典共享。",
    apiCheck: "请检查请求地址、模型和密钥。",
    apiSetup: "请先配置该服务的地址、模型和密钥。",
    apiSend: "发送",
    apiAuto: "打开词条时自动发送",
    apiCost: "会向所选服务发送查词内容，可能产生费用。",
    apiNetwork: "请求超时或连接失败。",
    apiResponse: "未收到可用的回复，请检查接口格式。",
    apiStorage: "无法读写本机密钥存储。",
    apiReset: "清除此服务的配置和密钥？",
    tryAgain: "重试",
    chooseMdx: "选择 MDX 词典",
    chooseMdd: "添加 MDD 资源（可选）",
    mdxHint: "电脑上引用原文件，手机上导入到应用内。可同时选择一本 MDX 和配套的 MDD 文件。",
    mdxInvalid: "词典或资源文件无法读取，请检查路径和文件格式。",
    mdxPick: "请选择一本 MDX 词典和可选的 MDD 资源。",
    mdxMissing: "这本词典未收录该词。",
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
    promptHelp: "用 <word> 代表要查的内容。需要指定回复语言时，直接写在模板里",
    sentencePrompt: "句子用的问题模板",
    sentencePromptHelp: "查整句时用这个；留空就用上面那个",
    richEditor: "富文本输入框",
    autoSend: "填好后自动发送",
    autoSendHelp: "关掉的话，填好后点一下“发送”才问",
    css: "页面样式（CSS）",
    cssPreview: "实时预览 CSS",
    cssPick: "选取元素",
    cssLive: "预览中",
    cssOriginal: "原网页",
    cssPicking: "在左侧点击元素，按 Esc 取消选取。",
    cssTip: "直接编辑 CSS 即时预览。选取元素可查看选择器和匹配数量。",
    cssElements: "当前元素及上级元素 · × 表示匹配数量",
    cssInsert: "添加样式规则",
    cssHide: "隐藏所有匹配元素",
    cssCopy: "复制 CSS 和选择器给 AI",
    cssCopied: "已复制提示词、选择器和 CSS，未发送网页内容。",
    cssAiPrompt: "请帮我整理下面的词典网页 CSS。按页面布局、隐藏元素、词条排版分组，保留原有效果和必要的覆盖顺序。优先使用稳定的选择器，不要误隐藏释义、例句或发音。以下选择器和匹配数仅供参考。只返回可直接粘贴的 CSS。",
    cssError: "无法连接预览页，请检查网页是否已加载。",
    cssDevTools: "开发者工具 F12",
    cssApply: "应用到表单",
    cssHelp: "加在页面上的 CSS，用来隐藏顶栏、调字号等",
    adBlock: "去广告",
    adBlockHelp: "挡掉常见广告网络的请求，并隐藏广告位",
    save: "保存",
    cancel: "取消",
    delete: "删除",
    deleteDictionaryQuestion: (name) => "删除“$name”？",
    deleteDictionaryNote: "它也会从所有预设里去掉。",
    nameMissing: "起个名字",
    urlNotHttp: "网址要以 http:// 或 https:// 开头",
    urlNoPlaceholder: "网址里要有 <word>",
    inputSelectorMissing: "填一下输入框的选择器",
    noPresetsTitle: "还没有预设",
    noPresetsMessage: "新建预设，选择词典、查询语言、类型和适用设备。",
    enabledPreset: "启用预设",
    copyPreset: "复制预设",
    copySuffix: "副本",
    priorityHint: "拖动调整优先级。每次查询默认使用第一个匹配的预设。",
    noMatch: "没有匹配的预设",
    unknownLanguage: "未识别语言",
    device: "适用设备",
    allDevices: "全部设备",
    mobile: "移动端",
    desktop: "电脑",
    inputKind: "查询类型",
    newPreset: "新建预设",
    editPreset: "编辑预设",
    textKindAny: "不限",
    textKindWord: "单词",
    textKindSentence: "句子",
    language: "语言",
    languageHelp: "根据查询内容自动识别语言",
    presetDictionaries: "词典和顺序",
    presetDictionariesHelp: "勾选词典，拖动调整显示顺序",
    dictionaryCount: (n) => "$n 个词典",
    deletePresetQuestion: (name) => "删除预设“$name”？",
    about: "关于",
    aboutTagline: "把好几本词典放在一起查",
    aboutInspiration: "灵感来自 Dictionariez",
    aboutCiyue: "MDX 解析使用词悦作者的 dict_reader（MIT）",
    licenses: "开源许可",
    version: "版本",
    linuxNoWebView: "Linux 版暂时还不能在应用里打开网页词典。",
    openInBrowserHint: "可以先复制下面的网址，用浏览器打开：",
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
    baseForm: "Base form",
    lemmaOn: "Base",
    lemmaOff: "Original",
    lookup: "Look up",
    dictionaries: "Dictionaries",
    presets: "Presets",
    settings: "Settings",
    searchHint: "Type a word or a sentence",
    presetLabel: "Preset",
    noDictionariesTitle: "No dictionaries yet",
    noDictionariesMessage: "Add the built-in set to start: German words, German sentences and English to German, with presets ready.",
    addBuiltIns: "Add built-in dictionaries",
    addBuiltInsHint: "German and English–German web dictionaries and AI pages, plus 3 presets",
    addDictionary: "Add a dictionary",
    lookupHintTitle: "What would you like to look up?",
    lookupHintMessage:
        "Enter a word or sentence and press Enter to match a preset.",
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
    apiSettings: "AI services",
    service: "Service",
    defaultService: "Use default service",
    setDefault: "Use as default",
    apiUrl: "Full request URL",
    endpointHelp: "Use HTTPS or HTTP on localhost. Re-enter the key after changing the URL.",
    apiModel: "Model ID",
    modelOptional: "Model ID (optional override)",
    apiKey: "API key",
    keyHint:
        "Saved on this device and shared by dictionaries using this service.",
    apiCheck: "Check the URL, model and key.",
    apiSetup: "Set up this service before asking.",
    apiSend: "Send",
    apiAuto: "Send automatically on opening a result",
    apiCost: "Sends your query to the service. Charges may apply.",
    apiNetwork: "Connection failed or timed out.",
    apiResponse: "No answer in the expected format.",
    apiStorage: "Cannot access secure storage.",
    apiReset: "Remove this service and its key?",
    tryAgain: "Retry",
    chooseMdx: "Choose MDX file",
    chooseMdd: "Add MDD resources (optional)",
    mdxHint: "Desktop uses the original files. Mobile imports a copy. Select one MDX and any companion MDD files.",
    mdxInvalid: "Cannot read this dictionary or resource. Check its location and format.",
    mdxPick: "Select one MDX and optional MDD files.",
    mdxMissing: "No entry for this word.",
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
    promptHelp: "Use <word> for the lookup text. Specify the reply language in the prompt if needed.",
    sentencePrompt: "Question for sentences",
    sentencePromptHelp: "Used for whole sentences; empty uses the one above",
    richEditor: "Rich text input box",
    autoSend: "Send once filled in",
    autoSendHelp: "When off, press Send to ask",
    css: "Page style (CSS)",
    cssPreview: "Preview CSS",
    cssPick: "Pick element",
    cssLive: "Live CSS",
    cssOriginal: "CSS off",
    cssPicking: "Click an element on the left. Esc cancels.",
    cssTip: "Edit CSS for a live preview. Pick an element to see selectors and match counts.",
    cssElements: "Element and ancestors · × matches",
    cssInsert: "Add rule",
    cssHide: "Hide all matches",
    cssCopy: "Copy CSS and selectors for AI",
    cssCopied: "Copied a prompt, selectors and CSS. Nothing was sent.",
    cssAiPrompt: "Organize this dictionary CSS by layout, hidden elements and typography. Preserve behavior and cascade. Prefer stable selectors. Keep definitions, examples and audio visible. Selector counts are for reference. Return only CSS.",
    cssError: "Cannot reach the preview. Check that the page has loaded.",
    cssDevTools: "DevTools F12",
    cssApply: "Apply to form",
    cssHelp: "CSS added to the page, to hide headers or change sizes",
    adBlock: "Block ads",
    adBlockHelp: "Blocks requests to common ad networks and hides ad slots",
    save: "Save",
    cancel: "Cancel",
    delete: "Delete",
    deleteDictionaryQuestion: (name) => "Delete “$name”?",
    deleteDictionaryNote: "It is removed from every preset too.",
    nameMissing: "Give it a name",
    urlNotHttp: "The address starts with http:// or https://",
    urlNoPlaceholder: "The address needs <word>",
    inputSelectorMissing: "Fill in the input box selector",
    noPresetsTitle: "No presets yet",
    noPresetsMessage:
        "Create a preset with dictionaries, language, query type and device.",
    enabledPreset: "Enable preset",
    copyPreset: "Duplicate preset",
    copySuffix: "copy",
    priorityHint: "Drag to set priority. Each lookup starts with the first matching preset.",
    noMatch: "No matching preset",
    unknownLanguage: "Unknown language",
    device: "Device",
    allDevices: "All devices",
    mobile: "Mobile",
    desktop: "Desktop",
    inputKind: "Query type",
    newPreset: "New preset",
    editPreset: "Edit preset",
    textKindAny: "Any",
    textKindWord: "Words",
    textKindSentence: "Sentences",
    language: "Language",
    languageHelp: "Language is detected from the query.",
    presetDictionaries: "Dictionaries and order",
    presetDictionariesHelp: "Select dictionaries and drag to reorder them.",
    dictionaryCount: (n) => n == 1 ? "1 dictionary" : "$n dictionaries",
    deletePresetQuestion: (name) => "Delete the preset “$name”?",
    about: "About",
    aboutTagline: "Many dictionaries, one lookup",
    aboutInspiration: "Inspired by Dictionariez",
    aboutCiyue: "MDX support via dict_reader by the author of Ciyue (MIT)",
    licenses: "Open source licenses",
    version: "Version",
    linuxNoWebView:
        "The Linux version can't open web dictionaries inside the app yet.",
    openInBrowserHint: "Copy this address and open it in a browser for now:",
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

extension KindLabel on PresetTextKind {
  String label(Strings s) => switch (this) {
    PresetTextKind.any => s.textKindAny,
    PresetTextKind.word => s.textKindWord,
    PresetTextKind.sentence => s.textKindSentence,
  };
}

extension DeviceLabel on PresetDevice {
  String label(Strings s) => switch (this) {
    PresetDevice.any => s.allDevices,
    PresetDevice.mobile => s.mobile,
    PresetDevice.desktop => s.desktop,
  };
}
