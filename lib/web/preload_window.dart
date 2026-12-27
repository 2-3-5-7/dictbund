// Pure sliding-window planner for concurrent web-dictionary preloading.

import "package:dictbund/data/library.dart";

/// Default concurrent web-dictionary window size per device class.
const defaultDesktopWebPreloadLimit = 8;
const defaultMobileWebPreloadLimit = 3;

/// Preset choices offered in Settings (`0` means preload all web dictionaries).
const webPreloadLimitChoices = [1, 2, 3, 5, 8, 0];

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
    final keepBefore = limit <= 1 ? 0 : (limit <= 3 ? 1 : 2);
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
