// Pure sliding-window planner for concurrent web-dictionary preloading.

import "package:dictbund/data/library.dart";

/// Default concurrent web-dictionary window size per device class. A computer
/// has the memory for all of them (`0`).
const defaultDesktopWebPreloadLimit = 0;
const defaultMobileWebPreloadLimit = 5;

/// Default max recently-visited local MDX WebViews kept mounted per lookup.
/// Independent of the web/AI-web preload quota; local dicts are never preloaded.
const defaultDesktopLocalWebViewLimit = 5;
const defaultMobileLocalWebViewLimit = 3;

/// Preset choices offered in Settings, odd so that as many stay loaded behind
/// the current one as ahead (`0` means preload all web dictionaries).
const webPreloadLimitChoices = [3, 5, 7, 0];

/// Updates the MRU list of visited local MDX tab indices when [currentIndex]
/// becomes active, evicting the least-recently-used entries beyond [limit].
/// When [resetQuery] is true, drops all non-current local tabs so a new lookup
/// only queries and renders the currently visible local dictionary.
List<int> updateLocalWebViewLru({
  required List<int> recent,
  required List<DictionaryKind> kinds,
  required int currentIndex,
  required int limit,
  required bool resetQuery,
}) {
  final isCurrentLocal =
      currentIndex >= 0 &&
      currentIndex < kinds.length &&
      kinds[currentIndex] == DictionaryKind.local;
  if (resetQuery) {
    return isCurrentLocal ? [currentIndex] : const [];
  }
  final next = <int>[
    for (final i in recent)
      if (i >= 0 &&
          i < kinds.length &&
          kinds[i] == DictionaryKind.local &&
          i != currentIndex)
        i,
  ];
  if (isCurrentLocal) {
    next.insert(0, currentIndex);
  }
  if (limit > 0 && next.length > limit) {
    return next.sublist(0, limit);
  }
  return next;
}

/// Whether [kind] is backed by an embedded WebView and participates in the
/// shared concurrent WebView preload/eviction sliding window.
bool isWebViewKind(DictionaryKind kind) =>
    kind == DictionaryKind.web || kind == DictionaryKind.chat;

/// Computes which dictionary indices should stay mounted in the concurrent
/// WebView sliding window when [currentIndex] is active.
///
/// Both [DictionaryKind.web] and [DictionaryKind.chat] share this quota so
/// nearby web dictionaries and AI web pages preload (and auto-submit) together
/// and release distant pages beyond [limit]. [DictionaryKind.api] and
/// [DictionaryKind.local] stay outside the WebView quota.
///
/// The current dictionary stays in the middle; with an even [limit] the spare
/// place goes to the one ahead. Near either end the window stops moving, so it
/// is always full.
///
/// [limit] `<= 0` means unlimited (all WebView-backed dictionaries).
/// The returned list is ordered by mount priority:
/// 1. [currentIndex] itself (if it is a WebView-backed dictionary),
/// 2. upcoming WebView-backed dictionaries after [currentIndex] in ascending order,
/// 3. look-back WebView-backed dictionaries before [currentIndex] from nearest to farthest.
List<int> computeWebPreloadWindow({
  required List<DictionaryKind> kinds,
  required int currentIndex,
  required int limit,
}) {
  final webIndices = [
    for (var i = 0; i < kinds.length; i++)
      if (isWebViewKind(kinds[i])) i,
  ];
  if (webIndices.isEmpty) return const [];

  final List<int> window;
  if (limit <= 0 || limit >= webIndices.length) {
    window = webIndices;
  } else {
    final anchorPos = _anchorPosition(webIndices, currentIndex);
    final keepBefore = (limit - 1) ~/ 2;
    final maxStart = webIndices.length - limit;
    final startPos = (anchorPos - keepBefore).clamp(0, maxStart);
    window = webIndices.sublist(startPos, startPos + limit);
  }

  final hasCurrent = window.contains(currentIndex);
  final after = [
    for (final idx in window)
      if (idx > currentIndex) idx,
  ];
  final before = [
    for (final idx in window.reversed)
      if (idx < currentIndex) idx,
  ];
  return [if (hasCurrent) currentIndex, ...after, ...before];
}

int _anchorPosition(List<int> webIndices, int currentIndex) {
  for (var i = 0; i < webIndices.length; i++) {
    if (webIndices[i] >= currentIndex) return i;
  }
  return webIndices.length - 1;
}
