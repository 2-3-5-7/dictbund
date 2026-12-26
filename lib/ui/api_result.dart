import "dart:async";

import "package:dictbund/api/ai_client.dart";
import "package:dictbund/api/profile_store.dart";
import "package:dictbund/data/web_config.dart";
import "package:dictbund/ui/api_settings.dart";
import "package:dictbund/ui/strings.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:material_ui/material_ui.dart";

class ApiResult extends ConsumerStatefulWidget {
  final WebDictionaryApi config;
  final String word;
  final bool active;
  const ApiResult({
    super.key,
    required this.config,
    required this.word,
    required this.active,
  });
  @override
  ConsumerState<ApiResult> createState() => _ApiResultState();
}

class _ApiResultState extends ConsumerState<ApiResult> {
  AiRequest? request;
  AsyncValue<String>? result;
  @override
  void initState() {
    super.initState();
    _auto();
  }

  @override
  void didUpdateWidget(ApiResult old) {
    super.didUpdateWidget(old);
    if (old.config != widget.config || old.word != widget.word) {
      request?.close();
      request = null;
      result = null;
    }
    _auto();
  }

  void _auto() {
    if (widget.active && result == null && !widget.config.manual) _start();
  }

  void _start() {
    final current = AiRequest(ref.read(aiProfilesProvider));
    request = current;
    result = const AsyncLoading();
    unawaited(_run(current));
  }

  Future<void> _run(AiRequest current) async {
    final answer = await AsyncValue.guard(
      () => current.lookup(widget.config, widget.word),
    );
    if (mounted && request == current) setState(() => result = answer);
  }

  @override
  void dispose() {
    request?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context);
    final snapshot = result;
    if (snapshot is AsyncLoading<String>) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot is AsyncData<String>) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SelectableText(
          snapshot.value,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6),
        ),
      );
    }
    final message = switch (snapshot?.error) {
      null => widget.config.promptFor(widget.word),
      ApiStatus(:final code) => "HTTP $code",
      AiFailure.setup => s.apiSetup,
      AiFailure.network => s.apiNetwork,
      AiFailure.response => s.apiResponse,
      _ => s.apiStorage,
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(message),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => setState(_start),
              child: Text(snapshot == null ? s.apiSend : s.tryAgain),
            ),
            TextButton(
              onPressed: () => openApiSettings(context, widget.config.provider),
              child: Text(s.apiSettings),
            ),
          ],
        ),
      ),
    );
  }
}
