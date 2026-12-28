import "dart:async";
import "dart:convert";
import "dart:io";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/data/api_cache.dart";
import "package:dictbund/data/api_cache_store.dart";
import "package:dictbund/data/history.dart";
import "package:dictbund/data/history_store.dart";
import "package:dictbund/data/library.dart";
import "package:dictbund/data/settings.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/state/providers.dart";
import "package:dictbund/ui/api_result.dart";
import "package:dictbund/ui/history_page.dart";
import "package:dictbund/ui/theme.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

class _FakeHeaders extends Fake implements HttpHeaders {
  @override
  ContentType? contentType;
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _FakeResponse extends Fake implements HttpClientResponse {
  final String body;
  @override
  final HttpHeaders headers;
  _FakeResponse(this.body, {ContentType? contentType})
    : headers = _FakeHeaders()..contentType = contentType;

  @override
  int get statusCode => 200;

  @override
  Stream<S> transform<S>(StreamTransformer<List<int>, S> streamTransformer) =>
      Stream<List<int>>.value(utf8.encode(body)).transform(streamTransformer);
}

class _FakeRequest extends Fake implements HttpClientRequest {
  final String Function(Map<String, dynamic> body) replyFor;
  final List<int> _buffer = [];
  @override
  bool followRedirects = false;
  @override
  final HttpHeaders headers = _FakeHeaders();

  _FakeRequest(this.replyFor);

  @override
  void add(List<int> data) => _buffer.addAll(data);

  @override
  Future<HttpClientResponse> close() async {
    final decoded = jsonDecode(utf8.decode(_buffer)) as Map<String, dynamic>;
    final reply = replyFor(decoded);
    final isSse = reply.startsWith("data:");
    return _FakeResponse(
      reply,
      contentType: isSse
          ? ContentType("text", "event-stream")
          : ContentType.json,
    );
  }
}

class _FakeHttpClient extends Fake implements HttpClient {
  final String Function(Map<String, dynamic> body) replyFor;
  @override
  Duration? connectionTimeout;

  _FakeHttpClient(this.replyFor);

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _FakeRequest(replyFor);

  @override
  void close({bool force = false}) {}
}

class _LocalProfiles implements AiProfiles {
  final String endpoint;
  _LocalProfiles(this.endpoint);

  @override
  Future<AiProfile?> read(AiService service) async =>
      AiProfile(endpoint, "local-key");

  @override
  Future<void> save(AiService service, AiProfile? profile) =>
      throw UnimplementedError();
}

void main() {
  group("LookupHistory", () {
    test(
      "aggregates inflected forms, counts frequency, and keeps German case",
      () {
        final t1 = DateTime.utc(2026, 12, 1, 10);
        final t2 = DateTime.utc(2026, 12, 2, 10);
        final t3 = DateTime.utc(2026, 12, 3, 10);

        var h = LookupHistory.empty;
        h = h.record(
          original: "Häusern",
          canonical: "Haus",
          language: "de",
          kind: PresetTextKind.word,
          at: t1,
        );
        h = h.record(
          original: "Hauses",
          canonical: "Haus",
          language: "de",
          kind: PresetTextKind.word,
          at: t2,
        );
        h = h.record(
          original: "Weg",
          canonical: "Weg",
          language: "de",
          kind: PresetTextKind.word,
          at: t2,
        );
        h = h.record(
          original: "weg",
          canonical: "weg",
          language: "de",
          kind: PresetTextKind.word,
          at: t2,
        );
        h = h.record(
          original: "House",
          canonical: "House",
          language: "en",
          kind: PresetTextKind.word,
          at: t2,
        );
        h = h.record(
          original: "house",
          canonical: "house",
          language: "en",
          kind: PresetTextKind.word,
          at: t3,
        );

        expect(h.length, 4);
        final haus = h.entries.firstWhere((e) => e.word == "Haus");
        expect(haus.count, 2);
        expect(haus.forms, ["Häusern", "Hauses"]);
        expect(haus.firstSeen, t1);
        expect(haus.lastSeen, t2);
        // English merges case; German keeps Weg vs weg distinct.
        expect(h.entries.where((e) => e.language == "en").single.count, 2);
        expect(h.entries.where((e) => e.word == "Weg").length, 1);
        expect(h.entries.where((e) => e.word == "weg").length, 1);
      },
    );

    test(
      "eviction protects frequent words over oldest single-lookup words",
      () {
        var h = LookupHistory.empty;
        final base = DateTime.utc(2026, 1, 1);
        // Record "Haus" twice early (frequent).
        h = h.record(
          original: "Haus",
          canonical: "Haus",
          language: "de",
          kind: PresetTextKind.word,
          at: base,
          maxEntries: 3,
        );
        h = h.record(
          original: "Haus",
          canonical: "Haus",
          language: "de",
          kind: PresetTextKind.word,
          at: base.add(const Duration(minutes: 1)),
          maxEntries: 3,
        );
        // Add three single-lookup words later -> oldest single-lookup ("eins") evicted, "Haus" kept.
        for (final (i, w) in ["eins", "zwei", "drei"].indexed) {
          h = h.record(
            original: w,
            canonical: w,
            language: "de",
            kind: PresetTextKind.word,
            at: base.add(Duration(hours: i + 1)),
            maxEntries: 3,
          );
        }
        expect(h.entries.map((e) => e.word).toSet(), {"Haus", "zwei", "drei"});
      },
    );

    test("FileHistoryStore saves, loads and handles corrupted files", () async {
      final dir = await Directory.systemTemp.createTemp("dictbund-hist-");
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = FileHistoryStore.inDirectory(dir);
      expect(await store.load(), isA<LookupHistory>());

      final saved = LookupHistory.empty.record(
        original: "Häusern",
        canonical: "Haus",
        language: "de",
        kind: PresetTextKind.word,
      );
      await store.save(saved);
      final loaded = await store.load();
      expect(loaded.entries.single.word, "Haus");
      expect(loaded.entries.single.forms, ["Häusern"]);

      File("${dir.path}/history.json").writeAsStringSync("{broken");
      expect((await store.load()).isEmpty, isTrue);
      expect(File("${dir.path}/history.json.broken").existsSync(), isTrue);
    });
  });

  group("ApiCache", () {
    test("LRU eviction protects frequent words and invalidates on model/prompt change", () {
      final base = DateTime.utc(2026, 1, 1);
      var c = ApiCache.empty;
      c = c.put(
        query: "Haus",
        dictionaryName: "AI",
        service: "deepseek",
        model: "deepseek-chat",
        prompt: "Define Haus",
        response: "房子",
        at: base,
        maxEntries: 2,
        protectedQueries: {"haus"},
      );
      c = c.put(
        query: "Auto",
        dictionaryName: "AI",
        service: "deepseek",
        model: "deepseek-chat",
        prompt: "Define Auto",
        response: "汽车",
        at: base.add(const Duration(minutes: 1)),
        maxEntries: 2,
        protectedQueries: {"haus"},
      );
      c = c.put(
        query: "Baum",
        dictionaryName: "AI",
        service: "deepseek",
        model: "deepseek-chat",
        prompt: "Define Baum",
        response: "树",
        at: base.add(const Duration(minutes: 2)),
        maxEntries: 2,
        protectedQueries: {"haus"},
      );
      // "Auto" (unprotected) is evicted; "Haus" (protected) and "Baum" (newest) survive.
      expect(c.entries.map((e) => e.query).toSet(), {"Haus", "Baum"});

      // Changing model or prompt misses cache cleanly.
      expect(
        c
            .find(
              service: "deepseek",
              model: "deepseek-chat",
              prompt: "Define Haus",
            )
            ?.response,
        "房子",
      );
      expect(
        c.find(
          service: "deepseek",
          model: "deepseek-reasoner",
          prompt: "Define Haus",
        ),
        isNull,
      );
      expect(
        c.find(
          service: "deepseek",
          model: "deepseek-chat",
          prompt: "Translate Haus",
        ),
        isNull,
      );
    });

    test("FileApiCacheStore round-trips multi-turn messages and legacy single-turn JSON", () async {
      final dir = await Directory.systemTemp.createTemp("dictbund-cache-");
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = FileApiCacheStore.inDirectory(dir);
      final cache = ApiCache.empty.put(
        query: "Haus",
        dictionaryName: "AI",
        service: "openrouter",
        model: "openai/gpt-4o-mini",
        prompt: "Define Haus",
        messages: const [
          AiMessage.user("Define Haus"),
          AiMessage.assistant("房屋"),
          AiMessage.user("Give an example"),
          AiMessage.assistant("Das Haus ist groß."),
        ],
      );
      await store.save(cache);
      final loaded = await store.load();
      final hit = loaded.find(
        service: "openrouter",
        model: "openai/gpt-4o-mini",
        prompt: "Define Haus",
      );
      expect(hit?.response, "房屋");
      expect(hit?.messages.length, 4);
      expect(hit?.messages.last.content, "Das Haus ist groß.");

      // Legacy v1 entry (only "response", no "messages") migrates cleanly.
      final legacy = ApiCache.fromJson({
        "entries": [
          {
            "query": "Baum",
            "service": "deepseek",
            "model": "deepseek-chat",
            "prompt": "Define Baum",
            "response": "树",
          },
        ],
      });
      final legacyHit = legacy.find(
        service: "deepseek",
        model: "deepseek-chat",
        prompt: "Define Baum",
      );
      expect(legacyHit?.messages.length, 2);
      expect(legacyHit?.response, "树");
    });

    test("reasoningEffort and extraParams map per provider, protect core keys, and scope cache", () {
      const profile = AiProfile("https://example.com/v1/chat/completions", "k");
      const msgs = [AiMessage.user("Hi")];

      // Default omits reasoning fields completely.
      final defBody = buildAiChatRequestBody(
        (
          service: AiService.openrouter,
          profile: profile,
          model: "openai/gpt-5",
          reasoningEffort: "",
          extraParams: const {},
        ),
        msgs,
        stream: true,
      );
      expect(defBody.containsKey("reasoning"), isFalse);
      expect(defBody.containsKey("reasoning_effort"), isFalse);
      expect(defBody.containsKey("thinking"), isFalse);
      expect(defBody["stream"], isTrue);

      // OpenRouter maps off -> none, medium -> medium, and merges extraParams.
      final orBody = buildAiChatRequestBody(
        (
          service: AiService.openrouter,
          profile: profile,
          model: "openai/gpt-5",
          reasoningEffort: "medium",
          extraParams: const {
            "provider": {"sort": "latency"},
            "model": "hijack",
            "messages": [],
            "stream": false,
          },
        ),
        msgs,
        stream: true,
      );
      expect(orBody["reasoning"], {"effort": "medium"});
      expect(orBody["provider"], {"sort": "latency"});
      expect(orBody["model"], "openai/gpt-5");
      expect(orBody["stream"], isTrue);
      expect((orBody["messages"] as List).length, 1);

      final orOff = buildAiChatRequestBody(
        (
          service: AiService.openrouter,
          profile: profile,
          model: "openai/gpt-5",
          reasoningEffort: "off",
          extraParams: const {
            "reasoning": {"effort": "high"},
          },
        ),
        msgs,
        stream: false,
      );
      // extraParams overrides quick selector when explicitly specified.
      expect(orOff["reasoning"], {"effort": "high"});
      expect(orOff.containsKey("stream"), isFalse);

      // Custom OpenAI-compatible uses reasoning_effort.
      final customBody = buildAiChatRequestBody(
        (
          service: AiService.custom,
          profile: profile,
          model: "o3-mini",
          reasoningEffort: "off",
          extraParams: const {"temperature": 0.2},
        ),
        msgs,
        stream: true,
      );
      expect(customBody["reasoning_effort"], "none");
      expect(customBody["temperature"], 0.2);

      // DeepSeek maps off -> disabled, low/medium/high -> enabled.
      final dsOn = buildAiChatRequestBody(
        (
          service: AiService.deepseek,
          profile: profile,
          model: "deepseek-chat",
          reasoningEffort: "low",
          extraParams: const {},
        ),
        msgs,
        stream: true,
      );
      expect(dsOn["thinking"], {"type": "enabled"});
      final dsOff = buildAiChatRequestBody(
        (
          service: AiService.deepseek,
          profile: profile,
          model: "deepseek-chat",
          reasoningEffort: "off",
          extraParams: const {},
        ),
        msgs,
        stream: true,
      );
      expect(dsOff["thinking"], {"type": "disabled"});

      // WebDictionaryApi JSON round-trip and canonical cache signature.
      const plain = WebDictionaryApi(
        provider: "openrouter",
        model: "openai/gpt-5",
        prompt: "Define <word>",
      );
      expect(plain.toJson().containsKey("reasoningEffort"), isFalse);
      expect(plain.toJson().containsKey("sentenceReasoningEffort"), isFalse);
      expect(plain.toJson().containsKey("extraParams"), isFalse);
      expect(plain.cacheOptionsSignatureFor("Haus"), "");
      expect(plain.cacheOptionsSignatureFor("Das ist ein Haus."), "");

      const tunedA = WebDictionaryApi(
        provider: "openrouter",
        model: "openai/gpt-5",
        prompt: "Define <word>",
        reasoningEffort: "low",
        sentenceReasoningEffort: "high",
        extraParams: '{"b": 2, "a": {"y": 1, "x": 0}}',
      );
      const tunedB = WebDictionaryApi(
        provider: "openrouter",
        model: "openai/gpt-5",
        prompt: "Define <word>",
        reasoningEffort: "low",
        sentenceReasoningEffort: "high",
        extraParams: '{"a": {"x": 0, "y": 1}, "b": 2}',
      );
      expect(tunedA.reasoningEffortFor("Haus"), "low");
      expect(tunedA.reasoningEffortFor("Das ist ein Haus."), "high");
      expect(
        tunedA.cacheOptionsSignatureFor("Haus"),
        tunedB.cacheOptionsSignatureFor("Haus"),
      );
      expect(
        tunedA.cacheOptionsSignatureFor("Haus"),
        isNot(tunedA.cacheOptionsSignatureFor("Das ist ein Haus.")),
      );
      expect(WebDictionaryApi.fromJson(tunedA.toJson()), tunedA);

      // ApiCache keeps options separate while remaining compatible with "".
      final c = ApiCache.empty.put(
        query: "Haus",
        dictionaryName: "AI",
        service: "openrouter",
        model: "openai/gpt-5",
        prompt: "Define Haus",
        options: tunedA.cacheOptionsSignatureFor("Haus"),
        response: "房屋（低推理）",
      );
      expect(
        c.find(
          service: "openrouter",
          model: "openai/gpt-5",
          prompt: "Define Haus",
        ),
        isNull,
      );
      expect(
        c
            .find(
              service: "openrouter",
              model: "openai/gpt-5",
              prompt: "Define Haus",
              options: tunedB.cacheOptionsSignatureFor("Haus"),
            )
            ?.response,
        "房屋（低推理）",
      );
    });

    test("streamChatResolved fires onThinking on reasoning SSE deltas and uses sentence effort", () async {
      final capturedBodies = <Map<String, dynamic>>[];
      String replyFor(Map<String, dynamic> body) {
        capturedBodies.add(body);
        return 'data: {"choices":[{"delta":{"reasoning":"Step 1"}}]}\n\n'
            'data: {"choices":[{"delta":{"reasoning_content":"Step 2"}}]}\n\n'
            'data: {"choices":[{"delta":{"content":"Answer"}}]}\n\n'
            "data: [DONE]\n\n";
      }

      await HttpOverrides.runZoned(() async {
        final profiles = _LocalProfiles(
          "http://127.0.0.1:12345/v1/chat/completions",
        );
        final req = AiRequest(profiles);
        final target = await req.resolve(
          const WebDictionaryApi(
            provider: "openrouter",
            model: "openai/gpt-5",
            prompt: "Define <word>",
            reasoningEffort: "low",
            sentenceReasoningEffort: "medium",
            extraParams: '{"provider":{"sort":"latency"}}',
          ),
          word: "Ich gehe nach Hause.",
        );
        var thinkingCalls = 0;
        final chunks = await req.streamChatResolved(target, const [
          AiMessage.user("Define Haus"),
        ], onThinking: () => thinkingCalls++).toList();
        expect(thinkingCalls, 1);
        expect(chunks.join(), "Answer");
        expect(capturedBodies.single["reasoning"], {"effort": "medium"});
        expect(capturedBodies.single["provider"], {"sort": "latency"});
      }, createHttpClient: (_) => _FakeHttpClient(replyFor));
    });

    testWidgets(
      "normalizeCjkMarkdown fixes CJK punctuation bold spans without touching code",
      (tester) async {
        const md =
            "- **词性：**动词，强变化动词\n"
            "- **简明释义： **找到；发现\n"
            "- 这是**（强变化）**动词\n"
            "- 代码 `**词性：**动词` 保持原样";
        final normalized = normalizeCjkMarkdown(md);
        expect(normalized, contains("`**词性：**动词`"));

        // Render via ApiResult cache hit so flutter_markdown_plus parses it end-to-end.
        final cache = ApiCache.empty.put(
          query: "finden",
          dictionaryName: "AI",
          service: "custom",
          model: "m",
          prompt: "finden",
          response: md,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              apiCacheStoreProvider.overrideWithValue(
                MemoryApiCacheStore(cache),
              ),
              initialApiCacheProvider.overrideWithValue(cache),
            ],
            child: MaterialApp(
              locale: const Locale("zh", "CN"),
              supportedLocales: const [Locale("zh", "CN"), Locale("en")],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: buildTheme(Palette.light),
              home: const Scaffold(
                body: ApiResult(
                  config: WebDictionaryApi(provider: "custom", model: "m"),
                  word: "finden",
                  active: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Rendered prose should contain the Chinese text cleanly without raw `**`,
        // while inline code preserves its literal `**词性：**`.
        expect(find.textContaining("词性："), findsNWidgets(2));
        expect(find.textContaining("**词性：**"), findsOneWidget);
        expect(find.textContaining("简明释义："), findsOneWidget);
        expect(find.textContaining("（强变化）"), findsOneWidget);
        expect(find.textContaining("**简明释义"), findsNothing);
        expect(find.textContaining("**（强变化"), findsNothing);
      },
    );
  });

  testWidgets(
    "ApiResult renders Markdown, supports follow-up, edit-and-resend, and multi-turn cache",
    (tester) async {
      final seenHistories = <List<Map<String, dynamic>>>[];
      var calls = 0;
      String replyFor(Map<String, dynamic> body) {
        calls++;
        final msgs = (body["messages"] as List).cast<Map<String, dynamic>>();
        seenHistories.add(msgs);
        final lastUser = msgs.last["content"] as String;
        return 'data: {"choices":[{"delta":{"content":"**Reply #$calls** "}}]}\n\n'
            'data: {"choices":[{"delta":{"content":"for $lastUser"}}]}\n\n'
            "data: [DONE]\n\n";
      }

      await HttpOverrides.runZoned(() async {
        final profiles = _LocalProfiles(
          "http://127.0.0.1:12345/v1/chat/completions",
        );
        final cacheStore = MemoryApiCacheStore();
        final settingsStore = MemorySettingsStore();
        const config = WebDictionaryApi(
          provider: "custom",
          model: "test-model",
          prompt: "Define <word>",
        );

        Widget buildView(WebDictionaryApi api) => ProviderScope(
          overrides: [
            aiProfilesProvider.overrideWithValue(profiles),
            apiCacheStoreProvider.overrideWithValue(cacheStore),
            initialApiCacheProvider.overrideWithValue(cacheStore.cache),
            settingsStoreProvider.overrideWithValue(settingsStore),
            initialSettingsProvider.overrideWithValue(settingsStore.settings),
          ],
          child: MaterialApp(
            locale: const Locale("zh", "CN"),
            supportedLocales: const [Locale("zh", "CN"), Locale("en")],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(Palette.light),
            home: Scaffold(
              body: ApiResult(
                config: api,
                word: "Haus",
                dictionaryName: "My AI",
                active: true,
              ),
            ),
          ),
        );

        Future<void> settle() async {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          await tester.pumpAndSettle();
        }

        await tester.pumpWidget(buildView(config));
        await settle();

        expect(calls, 1);
        expect(find.textContaining("Reply #1"), findsOneWidget);
        expect(find.textContaining("for Define Haus"), findsOneWidget);
        // The prompt itself is changed in the dictionary settings, not here.
        expect(find.byKey(const ValueKey("apiEditMsg_0")), findsNothing);
        expect(find.byKey(const ValueKey("apiCachedBadge")), findsNothing);
        expect(find.byKey(const ValueKey("apiStopBtn")), findsNothing);
        expect(cacheStore.cache.length, 1);

        // Send a follow-up question.
        await tester.enterText(
          find.byKey(const ValueKey("apiFollowUpInput")),
          "More examples",
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey("apiFollowUpSend")));
        await settle();

        expect(calls, 2);
        expect(seenHistories.last.length, 3);
        expect(seenHistories.last.last["content"], "More examples");
        expect(find.textContaining("Reply #2"), findsOneWidget);

        // Edit the follow-up message and resend.
        await tester.tap(find.byKey(const ValueKey("apiEditMsg_2")));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey("apiEditInput")),
          "Plural form?",
        );
        await tester.tap(find.byKey(const ValueKey("apiEditSendBtn")));
        await settle();

        expect(calls, 3);
        expect(seenHistories.last.length, 3);
        expect(seenHistories.last.last["content"], "Plural form?");
        expect(find.textContaining("Reply #3"), findsOneWidget);
        expect(find.textContaining("Reply #2"), findsNothing);

        // Fresh widget mount restores the full multi-turn conversation from cache with 0 network calls.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(buildView(config));
        await settle();

        expect(calls, 3);
        expect(find.byKey(const ValueKey("apiCachedBadge")), findsOneWidget);
        expect(find.textContaining("Reply #1"), findsOneWidget);
        expect(find.text("Plural form?"), findsOneWidget);
        expect(find.textContaining("Reply #3"), findsOneWidget);

        // Reset chat starts clean single-turn lookup and updates cache.
        await tester.tap(find.byKey(const ValueKey("apiResetChat")));
        await settle();

        expect(calls, 4);
        expect(seenHistories.last.length, 1);
        expect(find.textContaining("Reply #4"), findsOneWidget);
        expect(find.text("Plural form?"), findsNothing);

        // Zoom in/out persists to device-local AppSettings and resets cleanly.
        expect(find.text("100%"), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey("apiZoomIn")));
        await tester.pumpAndSettle();
        expect(settingsStore.settings.apiFontSize, isNotNull);
        expect(find.text("100%"), findsNothing);
        await tester.tap(find.byKey(const ValueKey("apiZoomReset")));
        await tester.pumpAndSettle();
        expect(settingsStore.settings.apiFontSize, isNull);
        expect(find.text("100%"), findsOneWidget);
      }, createHttpClient: (_) => _FakeHttpClient(replyFor));
    },
  );

  testWidgets(
    "HistoryPage sorts by frequency, filters by form, and returns tapped word",
    (tester) async {
      tester.view.physicalSize = const Size(800, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final base = DateTime.utc(2026, 12, 1);
      final history = LookupHistory.empty
          .record(
            original: "Häusern",
            canonical: "Haus",
            language: "de",
            kind: PresetTextKind.word,
            at: base,
          )
          .record(
            original: "Hauses",
            canonical: "Haus",
            language: "de",
            kind: PresetTextKind.word,
            at: base.add(const Duration(minutes: 1)),
          )
          .record(
            original: "Garten",
            canonical: "Garten",
            language: "de",
            kind: PresetTextKind.word,
            at: base.add(const Duration(minutes: 5)),
          );
      final store = MemoryHistoryStore(history);

      String? picked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            historyStoreProvider.overrideWithValue(store),
            initialHistoryProvider.overrideWithValue(history),
          ],
          child: MaterialApp(
            locale: const Locale("zh", "CN"),
            supportedLocales: const [Locale("zh", "CN"), Locale("en")],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(Palette.light),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    picked = await openHistoryPage(context);
                  },
                  child: const Text("Open"),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text("Open"));
      await tester.pumpAndSettle();

      // Recent order puts Garten above Haus.
      expect(
        tester.getTopLeft(find.text("Garten")).dy,
        lessThan(tester.getTopLeft(find.text("Haus")).dy),
      );
      expect(find.text("×2"), findsOneWidget);

      // Switch to frequency sort -> Haus (×2) moves above Garten (×1).
      await tester.tap(find.text("高频优先"));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text("Haus")).dy,
        lessThan(tester.getTopLeft(find.text("Garten")).dy),
      );

      // Filter by inflected form "Häusern" -> finds Haus, hides Garten.
      await tester.enterText(
        find.byKey(const ValueKey("historyFilter")),
        "Häusern",
      );
      await tester.pumpAndSettle();
      expect(find.text("Haus"), findsOneWidget);
      expect(find.text("Garten"), findsNothing);

      await tester.tap(find.text("Haus"));
      await tester.pumpAndSettle();
      expect(picked, "Haus");
    },
  );
}
