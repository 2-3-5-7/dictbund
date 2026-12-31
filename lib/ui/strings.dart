// The app's words in Chinese and English. Chinese is the default; English
// is used when the system language is not Chinese.

import "package:dictbund/data/library.dart";
import "package:dictbund/platform/windows_fonts.dart";
import "package:material_ui/material_ui.dart";

class Strings {
  final String lookup;
  final String dictionaries;
  final String presets;
  final String settings;
  final String baseForm;
  final String lemmaLabel;
  final String searchHint;
  final String presetLabel;
  final String noDictionariesTitle;
  final String noDictionariesMessage;
  final String importFromSync;
  final String addDictionary;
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
  final String addLocalFolder;
  final String localFolderRefresh;
  final String localFolderRemove;
  final String Function(String folder) localFolderRemoveQuestion;
  final String localFolderRemoveNote;
  final String localFolderEmpty;
  final String localFolderAlreadyAdded;
  final String Function(int added, int total) localFolderSynced;
  final String Function(int total) localFolderUpToDate;
  final String Function(int count) localMissingCount;
  final String localMissing;
  final String localFileNote;
  final String localFolderRemoveAll;
  final String mdxCacheTitle;
  final String Function(int count, String size) mdxCacheSummary;
  final String mdxCacheClear;
  final String mdxCacheClearQuestion;
  final String mdxCacheCleared;
  final String popupOpenFull;
  final String storagePermissionTitle;
  final String storagePermissionNote;
  final String storagePermissionGrant;
  final String apiSettings;
  final String service;
  final String serviceCustom;
  final String serviceName;
  final String serviceType;
  final String serviceAdd;
  final String serviceNotSet;
  final String serviceMissing;
  final String Function(List<String> names) serviceInUse;
  final String apiUrl;
  final String endpointHelp;
  final String apiModel;
  final String apiModelMissing;
  final String apiFetchModels;
  final String apiFetchingModels;
  final String apiPickModel;
  final String apiSearchModels;
  final String apiNoModels;
  final String apiKey;
  final String keyHint;
  final String apiCheck;
  final String apiSetup;
  final String apiNetwork;
  final String apiResponse;
  final String apiStorage;
  final String apiReset;
  final String apiTest;
  final String apiTesting;
  final String Function(int ms, String reply) apiTestOk;
  final String Function(int ms, int count) apiModelsOk;
  final String Function(String detail) apiTestFailed;
  final String apiFollowUpHint;
  final String apiStop;
  final String apiEdit;
  final String apiCopy;
  final String apiCopied;
  final String apiEditSend;
  final String apiResetChat;
  final String apiReasoning;
  final String apiReasoningHelp;
  final String apiReasoningAuto;
  final String apiReasoningOff;
  final String apiReasoningMinimal;
  final String apiReasoningLow;
  final String apiReasoningMedium;
  final String apiReasoningHigh;
  final String apiReasoningXhigh;
  final String apiExtraParams;
  final String apiExtraParamsHelp;
  final String apiExtraParamsInvalid;
  final String apiThinking;
  final String apiZoomOut;
  final String apiZoomIn;
  final String apiZoomReset;
  final String tryAgain;
  final String mdxInvalid;
  final String mdxMissing;
  final String newWebDictionary;
  final String newChatDictionary;
  final String newApiDictionary;
  final String newLocalDictionary;
  final String editDictionary;
  final String name;
  final String dictionaryLabel;
  final String dictionaryLabelHelp;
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
  final String promptMissing;
  final String promptAdd;
  final String promptEdit;
  final String promptText;
  final String promptUnnamed;
  final String promptDelete;
  final String Function(List<String> names) promptInUse;
  final String gotIt;
  final String css;
  final String cssPreview;
  final String cssRulesTab;
  final String cssCodeTab;
  final String cssLive;
  final String cssOriginal;
  final String cssEnableAll;
  final String cssDisableAll;
  final String cssInvert;
  final String cssRefreshCounts;
  final String cssJumpToCode;
  final String cssToggleComment;
  final String cssEmptyRules;
  final String cssTempAdBlockTooltip;
  final String quickLookupSection;
  final String selectionLookupTitle;
  final String selectionLookupOn;
  final String selectionLookupOff;
  final String selectionLookupOnHelp;
  final String selectionLookupService;
  final String selectionLookupHelp;
  final String selectionLookupAppInfo;
  final String selectionLookupAppInfoHelp;
  final String selectionLookupCopy;
  final String selectionLookupCopyHelp;
  final String selectionLookupCopyGrant;
  final String selectionLookupApps;
  final String selectionLookupAppSearch;
  final String webRemoteDebugTitle;
  final String webRemoteDebugOff;
  final String Function(int port) webRemoteDebugActive;
  final String webRemoteDebugRestart;
  final String webRemoteDebugAndroidOff;
  final String webRemoteDebugAndroidActive;
  final String shortcutsSection;
  final String summonHotkeyTitle;
  final String summonHotkeyUnset;
  final String summonHotkeyDialogHelp;
  final String summonHotkeyClear;
  final String summonHotkeyReset;
  final String summonHotkeyConflict;
  final String doubleCtrlCTitle;
  final String doubleCtrlCHelp;
  final String altDoubleClickTitle;
  final String altDoubleClickHelp;
  final String Function(int count) cssMutedBanner;
  final String cssRestoreAll;
  final String cssError;
  final String cssDevTools;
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
  final String duplicate;
  final String copySuffix;
  final String priorityHint;
  final String priorityHintTouch;
  final String noMatch;
  final String unknownLanguage;
  final String device;
  final String allDevices;
  final String mobile;
  final String desktop;
  final String inputKind;
  final String newPreset;
  final String editPreset;
  final String textKindWord;
  final String textKindSentence;
  final String duplicated;
  final String language;
  final String languageHelp;
  final String presetDictionaries;
  final String presetDictionariesHelp;
  final String presetSearchHint;
  final String presetNoMatch;
  final String presetNotSelected;
  final String Function(int count) dictionaryCount;
  final String Function(String name) deletePresetQuestion;
  final String about;
  final String aboutTagline;
  final String aboutInspiration;
  final String aboutCiyue;
  final String licenses;
  final String version;
  final String updateCheck;
  final String updateChecking;
  final String updateCurrent;
  final String updateCheckFailed;
  final String updateNonePublished;
  final String updateFailed;
  final String Function(String version) updateNew;
  final String Function(String version, String size) updateInstall;
  final String Function(String version) updateOpenPage;
  final String Function(int percent) updateDownloading;
  final String missingFontsTitle;
  final String Function(String font) missingFont;
  final String linuxNoWebView;
  final String openInBrowserHint;
  final String chatNoInput;
  final String chatFillFailed;
  final String chatRestart;
  final String disabled;
  final String webPreloadTitle;
  final String webPreloadHelp;
  final String webPreloadAll;
  final String Function(int count) webPreloadCount;
  final String webStatusLoading;
  final String webStatusReady;
  final String webStatusError;
  final String history;
  final String historyEmptyTitle;
  final String historyEmptyMessage;
  final String historySearchHint;
  final String historySortRecent;
  final String historySortFrequent;
  final String historyClear;
  final String historyClearQuestion;
  final String historyClearNote;
  final String Function(int count) historyCount;
  final String apiCached;
  final String apiRegenerate;
  final String apiCacheTitle;
  final String Function(int count, String size) apiCacheSummary;
  final String apiCacheClear;
  final String apiCacheClearQuestion;
  final String apiCacheCleared;
  final String syncTitle;
  final String syncSubtitle;
  final String localBackupTitle;
  final String localExport;
  final String localImport;
  final String includeHistoryAndCache;
  final String includeHistoryAndCacheHelp;
  final String exportSuccess;
  final String exportFailed;
  final String syncFailed;
  final String Function(String summary) importConfirmMessage;
  final String importConfirmTitle;
  final String importSuccess;
  final String importInvalid;
  final String githubTitle;
  final String githubRepo;
  final String githubToken;
  final String githubPush;
  final String githubPullLatest;
  final String githubLoadVersions;
  final String githubVersionsTitle;
  final String githubNoVersions;
  final String githubLatestTag;
  final String githubRestore;
  final String Function(String ref) githubPullConfirmTitle;
  final String githubPullConfirmNote;
  final String Function(String shortSha) githubPushDone;
  final String githubPushUpToDate;
  final String githubPullDone;
  final String githubRestoredHint;
  final String syncStatusSynced;
  final String syncStatusAhead;
  final String syncStatusBehind;
  final String syncStatusDiverged;
  final String syncStatusUnlinked;
  final String syncUnlinkedHint;
  final String syncChecking;
  final String syncCheckAgain;
  final String syncLocalOnly;
  final String syncLocalChanges;
  final String syncDifference;
  final String syncNoChanges;
  final String syncWillChange;
  final String syncChooseNote;
  final String syncUseLocal;
  final String syncUseRemote;
  final String syncReplace;
  final String syncExtrasOverwritten;
  final String syncExtrasOnly;
  final String syncFirstPush;
  final String syncBackupsTitle;
  final String syncBackupRestore;
  final String syncBackupRestored;
  final String Function(String version) syncLocalVersion;
  final String Function(String origin) syncRemoteChanges;
  final String Function(int count) syncMoreChanges;
  final String githubErrConfig;
  final String githubErrAuth;
  final String githubErrNotFound;
  final String githubErrNetwork;
  final String githubErrData;

  const Strings({
    required this.lookup,
    required this.dictionaries,
    required this.presets,
    required this.settings,
    required this.baseForm,
    required this.lemmaLabel,
    required this.searchHint,
    required this.presetLabel,
    required this.noDictionariesTitle,
    required this.noDictionariesMessage,
    required this.importFromSync,
    required this.addDictionary,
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
    required this.addLocalFolder,
    required this.localFolderRefresh,
    required this.localFolderRemove,
    required this.localFolderRemoveQuestion,
    required this.localFolderRemoveNote,
    required this.localFolderEmpty,
    required this.localFolderAlreadyAdded,
    required this.localFolderSynced,
    required this.localFolderUpToDate,
    required this.localMissingCount,
    required this.localMissing,
    required this.localFileNote,
    required this.localFolderRemoveAll,
    required this.mdxCacheTitle,
    required this.mdxCacheSummary,
    required this.mdxCacheClear,
    required this.mdxCacheClearQuestion,
    required this.mdxCacheCleared,
    required this.popupOpenFull,
    required this.storagePermissionTitle,
    required this.storagePermissionNote,
    required this.storagePermissionGrant,
    required this.apiSettings,
    required this.service,
    required this.serviceCustom,
    required this.serviceName,
    required this.serviceType,
    required this.serviceAdd,
    required this.serviceNotSet,
    required this.serviceMissing,
    required this.serviceInUse,
    required this.apiUrl,
    required this.endpointHelp,
    required this.apiModel,
    required this.apiModelMissing,
    required this.apiFetchModels,
    required this.apiFetchingModels,
    required this.apiPickModel,
    required this.apiSearchModels,
    required this.apiNoModels,
    required this.apiKey,
    required this.keyHint,
    required this.apiCheck,
    required this.apiSetup,
    required this.apiNetwork,
    required this.apiResponse,
    required this.apiStorage,
    required this.apiReset,
    required this.apiTest,
    required this.apiTesting,
    required this.apiTestOk,
    required this.apiModelsOk,
    required this.apiTestFailed,
    required this.apiFollowUpHint,
    required this.apiStop,
    required this.apiEdit,
    required this.apiCopy,
    required this.apiCopied,
    required this.apiEditSend,
    required this.apiResetChat,
    required this.apiReasoning,
    required this.apiReasoningHelp,
    required this.apiReasoningAuto,
    required this.apiReasoningOff,
    required this.apiReasoningMinimal,
    required this.apiReasoningLow,
    required this.apiReasoningMedium,
    required this.apiReasoningHigh,
    required this.apiReasoningXhigh,
    required this.apiExtraParams,
    required this.apiExtraParamsHelp,
    required this.apiExtraParamsInvalid,
    required this.apiThinking,
    required this.apiZoomOut,
    required this.apiZoomIn,
    required this.apiZoomReset,
    required this.tryAgain,
    required this.mdxInvalid,
    required this.mdxMissing,
    required this.newWebDictionary,
    required this.newChatDictionary,
    required this.newApiDictionary,
    required this.newLocalDictionary,
    required this.editDictionary,
    required this.name,
    required this.dictionaryLabel,
    required this.dictionaryLabelHelp,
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
    required this.promptMissing,
    required this.promptAdd,
    required this.promptEdit,
    required this.promptText,
    required this.promptUnnamed,
    required this.promptDelete,
    required this.promptInUse,
    required this.gotIt,
    required this.css,
    required this.cssPreview,
    required this.cssRulesTab,
    required this.cssCodeTab,
    required this.cssLive,
    required this.cssOriginal,
    required this.cssEnableAll,
    required this.cssDisableAll,
    required this.cssInvert,
    required this.cssRefreshCounts,
    required this.cssJumpToCode,
    required this.cssToggleComment,
    required this.cssEmptyRules,
    required this.cssTempAdBlockTooltip,
    required this.quickLookupSection,
    required this.selectionLookupTitle,
    required this.selectionLookupOn,
    required this.selectionLookupOff,
    required this.selectionLookupOnHelp,
    required this.selectionLookupService,
    required this.selectionLookupHelp,
    required this.selectionLookupAppInfo,
    required this.selectionLookupAppInfoHelp,
    required this.selectionLookupCopy,
    required this.selectionLookupCopyHelp,
    required this.selectionLookupCopyGrant,
    required this.selectionLookupApps,
    required this.selectionLookupAppSearch,
    required this.webRemoteDebugTitle,
    required this.webRemoteDebugOff,
    required this.webRemoteDebugActive,
    required this.webRemoteDebugRestart,
    required this.webRemoteDebugAndroidOff,
    required this.webRemoteDebugAndroidActive,
    required this.shortcutsSection,
    required this.summonHotkeyTitle,
    required this.summonHotkeyUnset,
    required this.summonHotkeyDialogHelp,
    required this.summonHotkeyClear,
    required this.summonHotkeyReset,
    required this.summonHotkeyConflict,
    required this.doubleCtrlCTitle,
    required this.doubleCtrlCHelp,
    required this.altDoubleClickTitle,
    required this.altDoubleClickHelp,
    required this.cssMutedBanner,
    required this.cssRestoreAll,
    required this.cssError,
    required this.cssDevTools,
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
    required this.duplicate,
    required this.copySuffix,
    required this.priorityHint,
    required this.priorityHintTouch,
    required this.noMatch,
    required this.unknownLanguage,
    required this.device,
    required this.allDevices,
    required this.mobile,
    required this.desktop,
    required this.inputKind,
    required this.newPreset,
    required this.editPreset,
    required this.textKindWord,
    required this.textKindSentence,
    required this.duplicated,
    required this.language,
    required this.languageHelp,
    required this.presetDictionaries,
    required this.presetDictionariesHelp,
    required this.presetSearchHint,
    required this.presetNoMatch,
    required this.presetNotSelected,
    required this.dictionaryCount,
    required this.deletePresetQuestion,
    required this.about,
    required this.aboutTagline,
    required this.aboutInspiration,
    required this.aboutCiyue,
    required this.licenses,
    required this.version,
    required this.updateCheck,
    required this.updateChecking,
    required this.updateCurrent,
    required this.updateCheckFailed,
    required this.updateNonePublished,
    required this.updateFailed,
    required this.updateNew,
    required this.updateInstall,
    required this.updateOpenPage,
    required this.updateDownloading,
    required this.missingFontsTitle,
    required this.missingFont,
    required this.linuxNoWebView,
    required this.openInBrowserHint,
    required this.chatNoInput,
    required this.chatFillFailed,
    required this.chatRestart,
    required this.disabled,
    required this.webPreloadTitle,
    required this.webPreloadHelp,
    required this.webPreloadAll,
    required this.webPreloadCount,
    required this.webStatusLoading,
    required this.webStatusReady,
    required this.webStatusError,
    required this.history,
    required this.historyEmptyTitle,
    required this.historyEmptyMessage,
    required this.historySearchHint,
    required this.historySortRecent,
    required this.historySortFrequent,
    required this.historyClear,
    required this.historyClearQuestion,
    required this.historyClearNote,
    required this.historyCount,
    required this.apiCached,
    required this.apiRegenerate,
    required this.apiCacheTitle,
    required this.apiCacheSummary,
    required this.apiCacheClear,
    required this.apiCacheClearQuestion,
    required this.apiCacheCleared,
    required this.syncTitle,
    required this.syncSubtitle,
    required this.localBackupTitle,
    required this.localExport,
    required this.localImport,
    required this.includeHistoryAndCache,
    required this.includeHistoryAndCacheHelp,
    required this.exportSuccess,
    required this.exportFailed,
    required this.syncFailed,
    required this.importConfirmMessage,
    required this.importConfirmTitle,
    required this.importSuccess,
    required this.importInvalid,
    required this.githubTitle,
    required this.githubRepo,
    required this.githubToken,
    required this.githubPush,
    required this.githubPullLatest,
    required this.githubLoadVersions,
    required this.githubVersionsTitle,
    required this.githubNoVersions,
    required this.githubLatestTag,
    required this.githubRestore,
    required this.githubPullConfirmTitle,
    required this.githubPullConfirmNote,
    required this.githubPushDone,
    required this.githubPushUpToDate,
    required this.githubPullDone,
    required this.githubRestoredHint,
    required this.syncStatusSynced,
    required this.syncStatusAhead,
    required this.syncStatusBehind,
    required this.syncStatusDiverged,
    required this.syncStatusUnlinked,
    required this.syncUnlinkedHint,
    required this.syncChecking,
    required this.syncCheckAgain,
    required this.syncLocalOnly,
    required this.syncLocalChanges,
    required this.syncDifference,
    required this.syncNoChanges,
    required this.syncWillChange,
    required this.syncChooseNote,
    required this.syncUseLocal,
    required this.syncUseRemote,
    required this.syncReplace,
    required this.syncExtrasOverwritten,
    required this.syncExtrasOnly,
    required this.syncFirstPush,
    required this.syncBackupsTitle,
    required this.syncBackupRestore,
    required this.syncBackupRestored,
    required this.syncLocalVersion,
    required this.syncRemoteChanges,
    required this.syncMoreChanges,
    required this.githubErrConfig,
    required this.githubErrAuth,
    required this.githubErrNotFound,
    required this.githubErrNetwork,
    required this.githubErrData,
  });

  static Strings of(BuildContext context) =>
      Localizations.localeOf(context).languageCode == "zh" ? zh : en;

  static final zh = Strings(
    baseForm: "查原形",
    lemmaLabel: "原形",
    lookup: "查词",
    dictionaries: "词典",
    presets: "预设",
    settings: "设置",
    searchHint: "输入单词或句子",
    presetLabel: "预设",
    noDictionariesTitle: "还没有词典",
    noDictionariesMessage: "从备份或 GitHub 同步导入你的词典配置，或者手动添加词典。",
    importFromSync: "从备份 / 同步导入",
    addDictionary: "添加词典",
    presetEmptyTitle: "这个预设里没有可用的词典",
    presetEmptyMessage: "去预设页给它勾几个词典，或者换一个预设。",
    openPresets: "打开预设",
    add: "添加",
    kindWeb: "网页词典",
    kindChat: "AI 网页词典",
    kindApi: "AI API 词典",
    kindLocal: "本地词典",
    kindWebHint: "在线查词网站，比如 Duden、DWDS",
    kindChatHint: "ChatGPT、DeepSeek 这类聊天网页，自动填好并发送问题",
    kindApiHint: "用自己的 API 密钥直接问 AI",
    kindLocalHint: "选择一个文件夹，递归扫描其中的 MDX 词典并自动关联 MDD",
    addLocalFolder: "本地词典目录",
    localFolderRefresh: "刷新目录",
    localFolderRemove: "移除目录",
    localFolderRemoveQuestion: (folder) => "移除目录“$folder”？",
    localFolderRemoveNote:
        "硬盘上的文件不会删除。里面的词典会保留在列表里，标为“本机没有”，别的设备照常使用。如果把词典记录也删掉，同步后别的设备上也会没有。",
    localFolderEmpty: "此目录下暂未找到 MDX 词典，拷入后点击右侧刷新",
    localFolderAlreadyAdded: "该目录已在列表中，已为你重新扫描",
    localFolderSynced: (added, total) => "已刷新（共 $total 本）：新增 $added 本",
    localFolderUpToDate: (total) => "目录已是最新（共 $total 本本地词典）",
    localMissingCount: (n) => "，另有 $n 本本机没有",
    localMissing: "本机没有",
    localFileNote: "词典靠它在本地词典目录里的位置和文件名识别。各设备上保持一致，设置就能同步；移动或改名后会当成新词典。",
    localFolderRemoveAll: "连词典记录一起删",
    mdxCacheTitle: "本地词典索引缓存",
    mdxCacheSummary: (n, size) => "$n 个索引 · 约 $size（用于加速大词典打开）",
    mdxCacheClear: "清空缓存",
    mdxCacheClearQuestion: "清空全部本地词典索引缓存？",
    mdxCacheCleared: "已清空本地词典索引缓存",
    popupOpenFull: "在完整窗口中打开",
    storagePermissionTitle: "需要文件访问权限",
    storagePermissionNote:
        "开启“所有文件访问权限”后，DictBund 可直接原地读取手机目录中的 MDX/MDD 离线词典，无需复制占用双倍空间。",
    storagePermissionGrant: "去授权",
    apiSettings: "AI 服务设置",
    service: "AI 服务",
    serviceCustom: "OpenAI 兼容接口",
    serviceName: "名称",
    serviceType: "类型",
    serviceAdd: "添加服务",
    serviceNotSet: "本机未配置",
    serviceMissing: "服务已删除",
    serviceInUse: (names) => "这些词典正在使用它，删除后要重新选择服务：${names.join("、")}",
    apiUrl: "完整请求地址",
    endpointHelp: "使用 HTTPS，或本机 HTTP。更换服务地址后请重新填写密钥。",
    apiModel: "模型名称",
    apiModelMissing: "请先选择或填写模型名称。",
    apiFetchModels: "拉取模型",
    apiFetchingModels: "拉取中…",
    apiPickModel: "选择模型",
    apiSearchModels: "搜索模型名称",
    apiNoModels: "没有匹配的模型",
    apiKey: "API 密钥",
    keyHint: "地址和密钥仅保存在本机，不会同步。",
    apiCheck: "请检查请求地址和密钥。",
    apiSetup: "请先在 AI 服务设置中配置地址和密钥，并在词典中填写模型名称。",
    apiNetwork: "请求超时或连接失败。",
    apiResponse: "未收到可用的回复，请检查接口格式。",
    apiStorage: "无法读写本机密钥存储。",
    apiReset: "删除此服务和它的密钥？",
    apiTest: "测试连接",
    apiTesting: "测试中…",
    apiTestOk: (ms, reply) => "已连通 · ${ms}ms · $reply",
    apiModelsOk: (ms, count) => "已连通 · ${ms}ms · 获取到 $count 个模型",
    apiTestFailed: (detail) => "连接失败：$detail",
    apiFollowUpHint: "继续追问…",
    apiStop: "停止",
    apiEdit: "编辑",
    apiCopy: "复制",
    apiCopied: "已复制",
    apiEditSend: "保存并重发",
    apiResetChat: "重置对话",
    apiReasoning: "推理强度",
    apiReasoningHelp: "默认则不传此参数。有些模型不支持“关闭”“极低”或“超高”，报错时换一档",
    apiReasoningAuto: "默认",
    apiReasoningOff: "关闭",
    apiReasoningMinimal: "极低",
    apiReasoningLow: "低",
    apiReasoningMedium: "中",
    apiReasoningHigh: "高",
    apiReasoningXhigh: "超高",
    apiExtraParams: "附加请求参数（JSON，可选）",
    apiExtraParamsHelp: '如 {"provider": {"sort": "latency"}} 或 {"temperature": 0.3}，合并进请求体且优先于上方推理强度',
    apiExtraParamsInvalid: "请输入合法的 JSON 对象（以 { 开头、} 结尾）",
    apiThinking: "思考中…",
    apiZoomOut: "缩小字号",
    apiZoomIn: "放大字号",
    apiZoomReset: "恢复默认字号",
    tryAgain: "重试",
    mdxInvalid: "词典或资源文件无法读取，请检查路径和文件格式。",
    mdxMissing: "这本词典未收录该词。",
    newWebDictionary: "新建网页词典",
    newChatDictionary: "新建 AI 网页词典",
    newApiDictionary: "新建 AI API 词典",
    newLocalDictionary: "新建本地词典",
    editDictionary: "编辑词典",
    name: "名字",
    dictionaryLabel: "标签（可选）",
    dictionaryLabelHelp: "当备注用，如 德中、德英-词、德德-句；只在词典管理、编辑预设和同预设重名时显示",
    urlTemplate: "查词网址",
    urlTemplateHelp: "用 <word> 代表要查的词，比如 https://www.dwds.de/wb/<word>",
    chatUrl: "聊天网页地址",
    chatUrlHelp: "打开就能直接提问的页面，比如 https://chat.deepseek.com/",
    inputSelector: "输入框",
    inputSelectorHelp: "输入框的 CSS 选择器，比如 textarea",
    submitSelector: "发送按钮",
    submitSelectorHelp: "发送按钮的 CSS 选择器；留空就按回车发送",
    prompt: "提示词模板",
    promptHelp: "用 <word> 代表要查的内容；没写的话，会接在最后一行。离开本页时保存，用它的词典都会跟着变",
    promptMissing: "请选择提示词模板",
    promptAdd: "新建模板",
    promptEdit: "编辑模板",
    promptText: "提示词",
    promptUnnamed: "未命名",
    promptDelete: "删除这个提示词模板？",
    promptInUse: (names) => "这些词典正在使用它，请先给它们换一个模板：${names.join("、")}",
    gotIt: "知道了",
    css: "页面样式（CSS）",
    cssPreview: "实时预览 CSS",
    cssRulesTab: "规则排查",
    cssCodeTab: "代码编辑",
    cssLive: "预览中",
    cssOriginal: "原网页",
    cssEnableAll: "全开",
    cssDisableAll: "全关",
    cssInvert: "反选",
    cssRefreshCounts: "刷新当前页命中数量",
    cssJumpToCode: "定位到代码",
    cssToggleComment: "注释/取消注释 (Ctrl+/)",
    cssEmptyRules: "暂无 CSS 规则，切换到「代码编辑」添加规则。",
    cssTempAdBlockTooltip: "调试时临时开关去广告（不修改词典保存的设置）",
    quickLookupSection: "快捷查词",
    selectionLookupTitle: "选字查词",
    selectionLookupOn: "已开启",
    selectionLookupOff: "未开启，点此设置",
    selectionLookupOnHelp: "把「选字查词」加到下拉快捷开关，不用时关掉，失灵时重启",
    selectionLookupService: "无障碍服务",
    selectionLookupHelp: "在其他应用里选中文字后，屏幕侧边会出现书本按钮，点一下就查词。按钮可以上下拖动，也可以拖到另一侧。\n\n点「无障碍服务」，找到「DictBund 选字查词」并打开。如果系统提示「受限设置」，点「应用信息」，在右上角菜单里允许受限设置，再回来开启。",
    selectionLookupAppInfo: "应用信息",
    selectionLookupAppInfoHelp: "省电策略、自启动、受限设置",
    selectionLookupCopy: "复制后自动查词",
    selectionLookupCopyHelp: "分屏时直接换词，否则弹窗",
    selectionLookupCopyGrant: "需要读取系统日志的权限，才知道你复制了文字。把手机或平板连上电脑，用 ADB 运行一次：",
    selectionLookupApps: "在这些应用里启用",
    selectionLookupAppSearch: "搜索应用",
    webRemoteDebugTitle: "WebView 远程调试",
    webRemoteDebugOff: "开启后暴露本机 CDP 端口 9222，供 Chrome DevTools 或 AI 实时调试网页",
    webRemoteDebugActive: (port) => "已开启 · 本机端口 127.0.0.1:$port",
    webRemoteDebugRestart: "重启 DictBund 后生效（127.0.0.1:9222）",
    webRemoteDebugAndroidOff: "开启后支持通过 USB / 局域网 ADB 调试网页（实时生效）",
    webRemoteDebugAndroidActive: "已开启 · 可通过 ADB / chrome://inspect 实时调试",
    shortcutsSection: "快捷查词",
    summonHotkeyTitle: "唤起查词窗口",
    summonHotkeyUnset: "未设置",
    summonHotkeyDialogHelp: "请直接按下想要的组合键（例如 Alt+F1、Ctrl+Alt+D）",
    summonHotkeyClear: "关闭快捷键",
    summonHotkeyReset: "恢复默认",
    summonHotkeyConflict: "该快捷键已被其他程序占用，请换一个组合键",
    doubleCtrlCTitle: "双击 Ctrl+C 查词",
    doubleCtrlCHelp: "快速连按两次 Ctrl+C，自动取剪贴板内容查词或查句",
    altDoubleClickTitle: "Alt + 左键双击查词",
    altDoubleClickHelp: "按住 Alt 双击单词自动取词，查完自动还原剪贴板",
    cssMutedBanner: (n) => "规则排查中已临时停用 $n 条规则",
    cssRestoreAll: "全部恢复",
    cssError: "无法连接预览页，请检查网页是否已加载。",
    cssDevTools: "开发者工具 F12",
    cssHelp: "加在页面上的 CSS，用来隐藏顶栏、调字号等（保存带注释版，查词时自动精简）",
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
    duplicate: "复制",
    copySuffix: "副本",
    priorityHint: "拖动调整优先级",
    priorityHintTouch: "长按拖动调整优先级",
    noMatch: "没有匹配的预设",
    unknownLanguage: "未识别语言",
    device: "适用设备",
    allDevices: "全部设备",
    mobile: "移动端",
    desktop: "PC",
    inputKind: "查询类型",
    newPreset: "新建预设",
    editPreset: "编辑预设",
    textKindWord: "单词",
    textKindSentence: "句子",
    duplicated: "已复制，现在编辑的是副本",
    language: "语言",
    languageHelp: "根据查询内容自动识别语言",
    presetDictionaries: "词典和顺序",
    presetDictionariesHelp: "勾选的词典排在前面，拖动调整显示顺序",
    presetSearchHint: "搜索名称或标签",
    presetNoMatch: "没有匹配的词典",
    presetNotSelected: "未勾选",
    dictionaryCount: (n) => "$n 个词典",
    deletePresetQuestion: (name) => "删除预设“$name”？",
    about: "更新与关于",
    aboutTagline: "把好几本词典放在一起查",
    aboutInspiration: "灵感来自 Dictionariez",
    aboutCiyue: "MDX 解析使用词悦作者的 dict_reader（MIT）",
    licenses: "开源许可",
    version: "版本",
    updateCheck: "检查更新",
    updateChecking: "正在检查…",
    updateCurrent: "已是最新",
    updateCheckFailed: "连接失败",
    updateNonePublished: "暂无发布",
    updateFailed: "更新失败",
    updateNew: (version) => "有新版本 $version",
    updateInstall: (version, size) => "更新到 $version（$size MB）",
    updateOpenPage: (version) => "下载 $version",
    updateDownloading: (percent) => "正在下载 $percent%",
    missingFontsTitle: "缺少字体",
    missingFont: (font) => switch (font) {
      latinFont => "$font（英文），暂用 Segoe UI",
      _ => "$font（中文），暂用微软雅黑",
    },
    linuxNoWebView: "Linux 版暂时还不能在应用里打开网页词典。",
    openInBrowserHint: "可以先复制下面的网址，用浏览器打开：",
    chatNoInput: "没找到输入框，可能需要先登录",
    chatFillFailed: "没能自动填进去，可以点“重新开始”或手动粘贴",
    chatRestart: "重新开始",
    disabled: "已停用",
    webPreloadTitle: "网页词典同时加载数",
    webPreloadHelp: "并发预加载相邻网页词典与 AI 网页词典以加速切换，超出上限自动释放较远页面",
    webPreloadAll: "全部（不限制）",
    webPreloadCount: (n) => n == 1 ? "1 本（仅当前）" : "$n 本",
    webStatusLoading: "加载中…",
    webStatusReady: "已就绪",
    webStatusError: "加载失败",
    history: "查词历史",
    historyEmptyTitle: "还没有查词记录",
    historyEmptyMessage: "每次查词会自动记录频次和词形，方便回顾高频词或以后导入 Anki。",
    historySearchHint: "筛选历史词条",
    historySortRecent: "最近查询",
    historySortFrequent: "高频优先",
    historyClear: "清空历史",
    historyClearQuestion: "清空全部查词历史？",
    historyClearNote: "不会影响词典配置和 AI 接口缓存。",
    historyCount: (n) => "共 $n 条记录",
    apiCached: "来自缓存",
    apiRegenerate: "重新生成",
    apiCacheTitle: "AI 接口结果缓存",
    apiCacheSummary: (n, size) => "$n 条缓存 · 约 $size（高频词优先保留）",
    apiCacheClear: "清空缓存",
    apiCacheClearQuestion: "清空全部 AI 接口缓存？",
    apiCacheCleared: "已清空 AI 接口缓存",
    syncTitle: "备份与同步",
    syncSubtitle: "本地导入导出 · GitHub 私有仓库",
    localBackupTitle: "本地导入与导出",
    localExport: "导出备份",
    localImport: "导入并覆盖",
    includeHistoryAndCache: "同时包含查词历史与 AI 缓存",
    includeHistoryAndCacheHelp: "默认仅包含词库（词典、CSS、预设）；不包含任何 API 密钥",
    exportSuccess: "备份已导出",
    exportFailed: "备份没能导出，请换个位置再试。",
    syncFailed: "操作没有完成，请再试一次。",
    importConfirmTitle: "导入并覆盖当前数据？",
    importConfirmMessage: (summary) => "将用备份文件覆盖本地数据：$summary。此操作不可撤销。",
    importSuccess: "已导入并覆盖本地数据",
    importInvalid: "无法读取备份文件，请检查 JSON 格式是否正确。",
    githubTitle: "GitHub 私有仓库同步",
    githubRepo: "仓库（用户名/仓库名）",
    githubToken: "Personal Access Token",
    githubPush: "推送到 GitHub",
    githubPullLatest: "拉取最新版本",
    githubLoadVersions: "查看历史版本",
    githubVersionsTitle: "最近提交版本（可用于还原）",
    githubNoVersions: "仓库里还没有提交记录。",
    githubLatestTag: "最新",
    githubRestore: "还原此版本",
    githubPullConfirmTitle: (ref) => "用 $ref 覆盖本机？",
    githubPullConfirmNote: "本机现在的词典和预设会先自动备份，可以在这一页恢复。",
    githubPushDone: (sha) => "已推送到 GitHub（$sha）",
    githubPushUpToDate: "云端已是最新，无需重复推送",
    githubPullDone: "已拉取并覆盖本地数据",
    githubRestoredHint: "已还原该历史版本到本地。确认无误后，点一次「推送到 GitHub」即可将它发布为最新提交。",
    syncStatusSynced: "已是最新",
    syncStatusAhead: "本机有改动，还没推送",
    syncStatusBehind: "GitHub 有新版本",
    syncStatusDiverged: "两边都有改动",
    syncStatusUnlinked: "还没有同步记录",
    syncUnlinkedHint: "第一次推送或拉取时选好留哪一边，以后就能自动判断谁有改动。",
    syncChecking: "正在检查 GitHub…",
    syncCheckAgain: "重新检查",
    syncLocalOnly: "现在只能看出本机有没有改动。",
    syncLocalChanges: "本机的改动",
    syncDifference: "本机和 GitHub 相比",
    syncNoChanges: "没有改动",
    syncWillChange: "本机会有这些变化",
    syncChooseNote:
        "要留下哪一边？选本机，GitHub 上现在这版仍在历史版本里；选 GitHub，本机的词典和预设会先自动备份，可以在这一页恢复。",
    syncUseLocal: "用本机的",
    syncUseRemote: "用 GitHub 的",
    syncReplace: "覆盖本机",
    syncExtrasOverwritten: "查词历史和 AI 缓存也会一起覆盖，这两样不备份。",
    syncExtrasOnly: "更新查词历史和 AI 缓存",
    syncFirstPush: "首次推送：",
    syncBackupsTitle: "本机自动备份（被覆盖前的词典和预设）",
    syncBackupRestore: "恢复",
    syncBackupRestored: "已恢复这份备份",
    syncLocalVersion: (version) => "上次同步：$version",
    syncRemoteChanges: (origin) => "GitHub 的改动（$origin）",
    syncMoreChanges: (count) => "另外还有 $count 处",
    githubErrConfig: "请先填写正确的仓库名（用户名/仓库名）和 Token。",
    githubErrAuth: "GitHub 认证失败或权限不足，请检查 Token 是否有 Contents 读写权限。",
    githubErrNotFound: "未找到仓库、分支或 library.json 文件。",
    githubErrNetwork: "连接 GitHub 超时或网络失败。",
    githubErrData: "仓库中的数据格式无效。",
  );

  static final en = Strings(
    baseForm: "Look up base form",
    lemmaLabel: "Base",
    lookup: "Look up",
    dictionaries: "Dictionaries",
    presets: "Presets",
    settings: "Settings",
    searchHint: "Type a word or a sentence",
    presetLabel: "Preset",
    noDictionariesTitle: "No dictionaries yet",
    noDictionariesMessage: "Import your setup from a backup or GitHub sync, or add dictionaries manually.",
    importFromSync: "Import / Sync",
    addDictionary: "Add a dictionary",
    presetEmptyTitle: "This preset has no dictionaries to show",
    presetEmptyMessage:
        "Tick some dictionaries for it on Presets, or pick another preset.",
    openPresets: "Open Presets",
    add: "Add",
    kindWeb: "Web dictionary",
    kindChat: "AI web dictionary",
    kindApi: "AI API dictionary",
    kindLocal: "Local dictionary",
    kindWebHint: "An online dictionary site, like Duden or DWDS",
    kindChatHint: "A chat page like ChatGPT or DeepSeek, with the question filled and sent automatically",
    kindApiHint: "Ask an AI directly with your own API key",
    kindLocalHint:
        "Pick a folder to recursively scan MDX dictionaries and pair MDD files",
    addLocalFolder: "Local dictionary folder",
    localFolderRefresh: "Refresh folder",
    localFolderRemove: "Remove folder",
    localFolderRemoveQuestion: (folder) => "Remove folder “$folder”?",
    localFolderRemoveNote: "Files on disk are not deleted. The dictionaries stay in the list, marked as not on this device, and keep working on your other devices. If you delete their entries too, syncing removes them there as well.",
    localFolderEmpty: "No MDX dictionaries found in this folder yet. Copy files in and tap Refresh.",
    localFolderAlreadyAdded: "Folder already added; rescanned for changes",
    localFolderSynced: (added, total) =>
        "Refreshed ($total total): $added added",
    localFolderUpToDate: (total) => "Up to date ($total local dictionaries)",
    localMissingCount: (n) => ", $n more not on this device",
    localMissing: "Not on this device",
    localFileNote: "A dictionary is recognised by its place in the local dictionary folder and its file name. Keep them the same on every device and its settings sync. Moved or renamed, it counts as a new one.",
    localFolderRemoveAll: "Delete entries too",
    mdxCacheTitle: "Local dictionary index cache",
    mdxCacheSummary: (n, size) =>
        "$n indexes · ~$size (speeds up opening large MDX files)",
    mdxCacheClear: "Clear cache",
    mdxCacheClearQuestion: "Clear all local dictionary index caches?",
    mdxCacheCleared: "Local dictionary index cache cleared",
    popupOpenFull: "Open in full app",
    storagePermissionTitle: "Storage access needed",
    storagePermissionNote: "Grant All Files Access so DictBund can read MDX/MDD dictionaries directly from your folders without copying large files.",
    storagePermissionGrant: "Grant access",
    apiSettings: "AI services",
    service: "AI service",
    serviceCustom: "OpenAI Compatible",
    serviceName: "Name",
    serviceType: "Type",
    serviceAdd: "Add service",
    serviceNotSet: "Not set up on this device",
    serviceMissing: "Deleted service",
    serviceInUse: (names) =>
        "These dictionaries use it and will need another service: ${names.join(", ")}",
    apiUrl: "Full request URL",
    endpointHelp: "Use HTTPS or HTTP on localhost. Re-enter the key after changing the URL.",
    apiModel: "Model ID",
    apiModelMissing: "Choose or enter a model ID first.",
    apiFetchModels: "Fetch models",
    apiFetchingModels: "Fetching…",
    apiPickModel: "Choose model",
    apiSearchModels: "Search models",
    apiNoModels: "No matching models",
    apiKey: "API key",
    keyHint: "The address and key stay on this device and are never synced.",
    apiCheck: "Check the URL and API key.",
    apiSetup: "Configure this service in AI settings and choose a model for this dictionary.",
    apiNetwork: "Connection failed or timed out.",
    apiResponse: "No answer in the expected format.",
    apiStorage: "Cannot access secure storage.",
    apiReset: "Remove this service and its key?",
    apiTest: "Test connection",
    apiTesting: "Testing…",
    apiTestOk: (ms, reply) => "Connected · ${ms}ms · $reply",
    apiModelsOk: (ms, count) => "Connected · ${ms}ms · $count models",
    apiTestFailed: (detail) => "Connection failed: $detail",
    apiFollowUpHint: "Ask a follow-up…",
    apiStop: "Stop",
    apiEdit: "Edit",
    apiCopy: "Copy",
    apiCopied: "Copied",
    apiEditSend: "Save & resend",
    apiResetChat: "Reset chat",
    apiReasoning: "Reasoning effort",
    apiReasoningHelp:
        "Default omits it. Not every model takes Off, Minimal or Extra high",
    apiReasoningAuto: "Default",
    apiReasoningOff: "Off",
    apiReasoningMinimal: "Minimal",
    apiReasoningLow: "Low",
    apiReasoningMedium: "Medium",
    apiReasoningHigh: "High",
    apiReasoningXhigh: "Extra high",
    apiExtraParams: "Extra request JSON (optional)",
    apiExtraParamsHelp: 'e.g. {"provider": {"sort": "latency"}} or {"temperature": 0.3}; merged into the request body',
    apiExtraParamsInvalid: "Enter a valid JSON object (e.g. {...})",
    apiThinking: "Thinking…",
    apiZoomOut: "Decrease text size",
    apiZoomIn: "Increase text size",
    apiZoomReset: "Reset text size",
    tryAgain: "Retry",
    mdxInvalid: "Cannot read this dictionary or resource. Check its location and format.",
    mdxMissing: "No entry for this word.",
    newWebDictionary: "New web dictionary",
    newChatDictionary: "New AI web dictionary",
    newApiDictionary: "New AI API dictionary",
    newLocalDictionary: "New local dictionary",
    editDictionary: "Edit dictionary",
    name: "Name",
    dictionaryLabel: "Label (optional)",
    dictionaryLabelHelp: "A short note such as DE-EN or DE-EN-words; shown when managing dictionaries and presets, and when names repeat in a preset",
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
    prompt: "Prompt template",
    promptHelp: "Use <word> for the lookup text; without it, the text goes on the last line. Saved when you leave this page, for every dictionary that uses it.",
    promptMissing: "Choose a prompt template",
    promptAdd: "New template",
    promptEdit: "Edit template",
    promptText: "Prompt",
    promptUnnamed: "Untitled",
    promptDelete: "Delete this prompt template?",
    promptInUse: (names) =>
        "These dictionaries use it. Give them another template first: ${names.join(", ")}",
    gotIt: "OK",
    css: "Page style (CSS)",
    cssPreview: "Preview CSS",
    cssRulesTab: "Rules",
    cssCodeTab: "Code",
    cssLive: "Live CSS",
    cssOriginal: "CSS off",
    cssEnableAll: "All on",
    cssDisableAll: "All off",
    cssInvert: "Invert",
    cssRefreshCounts: "Refresh DOM match counts",
    cssJumpToCode: "Jump to code",
    cssToggleComment: "Toggle comment (Ctrl+/)",
    cssEmptyRules: "No CSS rules yet. Switch to Code to add rules.",
    cssTempAdBlockTooltip: "Temporarily toggle ad blocking for preview (does not change saved dictionary setting)",
    quickLookupSection: "Quick lookup",
    selectionLookupTitle: "Selection lookup",
    selectionLookupOn: "On",
    selectionLookupOff: "Off. Tap to set up",
    selectionLookupOnHelp:
        "Add it to quick settings to turn it off or restart it",
    selectionLookupService: "Accessibility service",
    selectionLookupHelp: "When you select text in another app, a book button appears at the side of the screen. Tap it to look the text up. Drag it up, down or to the other side.\n\nTap Accessibility service, then find DictBund selection lookup and switch it on. If Android says the setting is restricted, tap App info, allow restricted settings in the menu at the top right, then come back.",
    selectionLookupAppInfo: "App info",
    selectionLookupAppInfoHelp: "Battery, autostart, restricted settings",
    selectionLookupCopy: "Look up copied text",
    selectionLookupCopyHelp: "In split screen or a popup",
    selectionLookupCopyGrant: "DictBund has to read the system log to know that you copied something. Connect the device to a computer and run this once with ADB:",
    selectionLookupApps: "Use it in these apps",
    selectionLookupAppSearch: "Search apps",
    webRemoteDebugTitle: "WebView remote debugging",
    webRemoteDebugOff: "Expose localhost CDP port 9222 for Chrome DevTools or AI live DOM inspection",
    webRemoteDebugActive: (port) => "Active on 127.0.0.1:$port",
    webRemoteDebugRestart: "Restart DictBund to apply (127.0.0.1:9222)",
    webRemoteDebugAndroidOff: "Allow live WebView inspection over USB or Wi-Fi ADB (takes effect immediately)",
    webRemoteDebugAndroidActive:
        "Active · ready for ADB / chrome://inspect live debugging",
    shortcutsSection: "Quick lookup",
    summonHotkeyTitle: "Summon lookup window",
    summonHotkeyUnset: "Not set",
    summonHotkeyDialogHelp:
        "Press your desired key combination (e.g. Alt+F1, Ctrl+Alt+D)",
    summonHotkeyClear: "Disable",
    summonHotkeyReset: "Reset",
    summonHotkeyConflict: "This shortcut is already in use by another app",
    doubleCtrlCTitle: "Double Ctrl+C lookup",
    doubleCtrlCHelp:
        "Press Ctrl+C twice quickly to look up the copied word or sentence",
    altDoubleClickTitle: "Alt + Double-click lookup",
    altDoubleClickHelp: "Hold Alt and double-click a word to look it up while preserving your clipboard",
    cssMutedBanner: (n) => "$n rules temporarily muted in Rules view",
    cssRestoreAll: "Restore all",
    cssError: "Cannot reach the preview. Check that the page has loaded.",
    cssDevTools: "DevTools F12",
    cssHelp: "CSS added to the page, to hide headers or change sizes (comments kept for debugging, minified on lookup)",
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
    duplicate: "Copy",
    copySuffix: "copy",
    priorityHint: "Drag to set priority",
    priorityHintTouch: "Long-press and drag to set priority",
    noMatch: "No matching preset",
    unknownLanguage: "Unknown language",
    device: "Device",
    allDevices: "All devices",
    mobile: "Mobile",
    desktop: "Desktop",
    inputKind: "Query type",
    newPreset: "New preset",
    editPreset: "Edit preset",
    textKindWord: "Words",
    textKindSentence: "Sentences",
    duplicated: "Copied; you are now editing the copy",
    language: "Language",
    languageHelp: "Language is detected from the query.",
    presetDictionaries: "Dictionaries and order",
    presetDictionariesHelp:
        "Selected dictionaries come first. Drag to reorder them.",
    presetSearchHint: "Search names or labels",
    presetNoMatch: "No matching dictionaries",
    presetNotSelected: "Not selected",
    dictionaryCount: (n) => n == 1 ? "1 dictionary" : "$n dictionaries",
    deletePresetQuestion: (name) => "Delete the preset “$name”?",
    about: "Updates & about",
    aboutTagline: "Many dictionaries, one lookup",
    aboutInspiration: "Inspired by Dictionariez",
    aboutCiyue: "MDX support via dict_reader by the author of Ciyue (MIT)",
    licenses: "Open source licenses",
    version: "Version",
    updateCheck: "Check for updates",
    updateChecking: "Checking…",
    updateCurrent: "Up to date",
    updateCheckFailed: "Connection failed",
    updateNonePublished: "Nothing published yet",
    updateFailed: "Update failed",
    updateNew: (version) => "$version available",
    updateInstall: (version, size) => "Update to $version ($size MB)",
    updateOpenPage: (version) => "Download $version",
    updateDownloading: (percent) => "Downloading $percent%",
    missingFontsTitle: "Missing fonts",
    missingFont: (font) => switch (font) {
      latinFont => "$font (Latin letters), using Segoe UI",
      _ => "$font (Chinese), using Microsoft YaHei",
    },
    linuxNoWebView:
        "The Linux version can't open web dictionaries inside the app yet.",
    openInBrowserHint: "Copy this address and open it in a browser for now:",
    chatNoInput: "No input box found; you may need to sign in first",
    chatFillFailed: "Couldn't fill it in automatically; try Start over or paste it yourself",
    chatRestart: "Start over",
    disabled: "Off",
    webPreloadTitle: "Concurrent web dictionaries",
    webPreloadHelp: "Preloads nearby web and AI web dictionaries for instant switching and releases distant tabs beyond this limit",
    webPreloadAll: "All (no limit)",
    webPreloadCount: (n) => n == 1 ? "1 (current only)" : "$n",
    webStatusLoading: "Loading…",
    webStatusReady: "Ready",
    webStatusError: "Load failed",
    history: "Lookup history",
    historyEmptyTitle: "No lookup history yet",
    historyEmptyMessage: "Words and frequencies are tracked automatically so you can review frequent terms or export them later.",
    historySearchHint: "Filter history",
    historySortRecent: "Recent",
    historySortFrequent: "Most frequent",
    historyClear: "Clear history",
    historyClearQuestion: "Clear all lookup history?",
    historyClearNote: "Your dictionaries and AI cache will not be affected.",
    historyCount: (n) => n == 1 ? "1 entry" : "$n entries",
    apiCached: "Cached",
    apiRegenerate: "Regenerate",
    apiCacheTitle: "AI API cache",
    apiCacheSummary: (n, size) =>
        "$n cached · ~$size (frequent words protected)",
    apiCacheClear: "Clear cache",
    apiCacheClearQuestion: "Clear all cached AI API responses?",
    apiCacheCleared: "AI API cache cleared",
    syncTitle: "Backup & Sync",
    syncSubtitle: "Local export/import · Private GitHub repo",
    localBackupTitle: "Local export & import",
    localExport: "Export backup",
    localImport: "Import (overwrite)",
    includeHistoryAndCache: "Include lookup history & AI cache",
    includeHistoryAndCacheHelp: "Default includes only your library (dictionaries, CSS, presets); API keys are never included",
    exportSuccess: "Backup exported",
    exportFailed: "Could not export the backup. Try another location.",
    syncFailed: "That did not finish. Please try again.",
    importConfirmTitle: "Import and overwrite local data?",
    importConfirmMessage: (summary) =>
        "This will overwrite local data with: $summary. This cannot be undone.",
    importSuccess: "Local data overwritten from backup",
    importInvalid:
        "Could not read backup file. Check that it is valid DictBund JSON.",
    githubTitle: "GitHub private repo sync",
    githubRepo: "Repository (owner/repo)",
    githubToken: "Personal Access Token",
    githubPush: "Push to GitHub",
    githubPullLatest: "Pull latest",
    githubLoadVersions: "Recent versions",
    githubVersionsTitle: "Recent commits (restore an earlier version)",
    githubNoVersions: "No commits in this repository yet.",
    githubLatestTag: "Latest",
    githubRestore: "Restore",
    githubPullConfirmTitle: (ref) => "Overwrite this device with $ref?",
    githubPullConfirmNote: "The dictionaries and presets here are backed up first and can be restored on this page.",
    githubPushDone: (sha) => "Pushed to GitHub ($sha)",
    githubPushUpToDate: "Already up to date on GitHub",
    githubPullDone: "Pulled and overwritten local data",
    githubRestoredHint: "Restored to local. Once verified, press Push to publish it as the new latest commit.",
    syncStatusSynced: "Up to date",
    syncStatusAhead: "Changes here not pushed yet",
    syncStatusBehind: "GitHub has a newer version",
    syncStatusDiverged: "Both sides have changes",
    syncStatusUnlinked: "Not synced on this device yet",
    syncUnlinkedHint: "Choose which side to keep on the first push or pull. After that, changes on either side are recognized.",
    syncChecking: "Checking GitHub…",
    syncCheckAgain: "Check again",
    syncLocalOnly: "Only changes on this device can be shown for now.",
    syncLocalChanges: "Changes on this device",
    syncDifference: "This device compared with GitHub",
    syncNoChanges: "No changes",
    syncWillChange: "What changes on this device",
    syncChooseNote: "Which side should stay? If you keep this device, the version on GitHub stays in its history. If you keep GitHub, the dictionaries and presets here are backed up first and can be restored on this page.",
    syncUseLocal: "Keep this device",
    syncUseRemote: "Keep GitHub",
    syncReplace: "Overwrite",
    syncExtrasOverwritten:
        "Lookup history and AI cache are overwritten too, without a backup.",
    syncExtrasOnly: "Update lookup history and AI cache",
    syncFirstPush: "First push:",
    syncBackupsTitle:
        "Automatic backups (dictionaries and presets before an overwrite)",
    syncBackupRestore: "Restore",
    syncBackupRestored: "Backup restored",
    syncLocalVersion: (version) => "Last synced: $version",
    syncRemoteChanges: (origin) => "Changes on GitHub ($origin)",
    syncMoreChanges: (count) => "and $count more",
    githubErrConfig: "Enter a valid repository (owner/repo) and token first.",
    githubErrAuth: "GitHub authentication failed. Check that the token has Contents read/write permission.",
    githubErrNotFound: "Repository, branch, or library.json was not found.",
    githubErrNetwork: "Connection to GitHub failed or timed out.",
    githubErrData: "Remote data format is invalid.",
  );
}

extension KindLabel on PresetTextKind {
  String label(Strings s) => switch (this) {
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
