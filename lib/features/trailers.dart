import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../core/adaptive.dart';
import '../core/state.dart';
import '../core/suggestions.dart';
import '../core/ui.dart';
import 'people.dart';

typedef Trailer = ({String key, String title});

class CastAndTrailers extends ConsumerWidget {
  const CastAndTrailers({
    required this.cast,
    required this.trailers,
    required this.name,
    required this.item,
    this.suggested,
    this.backdrop,
    super.key,
  });

  final List<CastMember> cast;
  final List<Trailer> trailers;
  final String name;
  final String item;
  final String? suggested;
  final String? backdrop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = <({String key, String? title})>[
      for (final t in trailers)
        if (ref.watch(trailerProvider(t.key)).value case final state?
            when state.available)
          (key: t.key, title: t.title.isEmpty ? state.title : t.title),
      if (suggested case final video? when !trailers.any((t) => t.key == video))
        if (ref.watch(checkedTrailerProvider((item: item, video: video))).value
            case final title?)
          (key: video, title: title),
    ];
    Widget row(double width) =>
        TrailerRow(shown: shown, name: name, backdrop: backdrop, width: width);
    if (context.wide && cast.isNotEmpty && shown.length == 1) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: CastRow(cast, wrap: true)),
          SizedBox(width: 372, child: row(340)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cast.isNotEmpty) CastRow(cast),
        if (shown.isNotEmpty)
          row(
            shown.length > 1
                ? 270
                : (MediaQuery.sizeOf(context).width - 32).clamp(236, 420),
          ),
      ],
    );
  }
}

class TrailerRow extends StatelessWidget {
  const TrailerRow({
    required this.shown,
    required this.name,
    required this.width,
    this.backdrop,
    super.key,
  });

  final List<({String key, String? title})> shown;
  final String name;
  final double width;
  final String? backdrop;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(context.tr('Trailers & More', 'Bandes-annonces')),
        SizedBox(
          height: width * 9 / 16 + 8 + 44 * context.textGrowth,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: shown.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => _TrailerCard(
              videoKey: shown[i].key,
              title:
                  shown[i].title ??
                  context.tr('Trailer: $name', 'Bande-annonce : $name'),
              width: width,
              backdrop: backdrop,
            ),
          ),
        ),
      ],
    );
  }
}

class _TrailerCard extends StatelessWidget {
  const _TrailerCard({
    required this.videoKey,
    required this.title,
    required this.width,
    this.backdrop,
  });

  final String videoKey;
  final String title;
  final double width;
  final String? backdrop;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => TrailerScreen(videoKey: videoKey, title: title),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  NetImage(
                    'https://i.ytimg.com/vi/$videoKey/hqdefault.jpg',
                    cacheWidth: 640,
                    fallback: NetImage(
                      backdrop,
                      cacheWidth: 640,
                      fallback: const ColoredBox(color: Palette.raised),
                    ),
                  ),
                  const ColoredBox(color: Color(0x26000000)),
                  const Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0x80000000),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.play_circle_outline, size: 56),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class TrailerScreen extends StatefulWidget {
  const TrailerScreen({required this.videoKey, required this.title, super.key});

  final String videoKey;
  final String title;

  @override
  State<TrailerScreen> createState() => _TrailerScreenState();
}

class _TrailerScreenState extends State<TrailerScreen> {
  late final WebViewController _web;
  bool _failed = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    Playback.active = true;
    unawaited(
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]),
    );
    _web =
        WebViewController.fromPlatformCreationParams(
            Platform.isMacOS || Platform.isIOS
                ? WebKitWebViewControllerCreationParams(
                    allowsInlineMediaPlayback: true,
                    mediaTypesRequiringUserAction: const {},
                  )
                : const PlatformWebViewControllerCreationParams(),
          )
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..addJavaScriptChannel(
            'App',
            onMessageReceived: (m) => _on(m.message),
          )
          ..setNavigationDelegate(
            NavigationDelegate(
              onNavigationRequest: (r) =>
                  r.isMainFrame && !r.url.startsWith(_origin)
                  ? NavigationDecision.prevent
                  : NavigationDecision.navigate,
              onWebResourceError: (e) {
                if (e.isForMainFrame ?? false) _on('error');
              },
            ),
          )
          ..loadHtmlString(_page(widget.videoKey), baseUrl: _origin);
    if (!Platform.isMacOS) unawaited(_web.setBackgroundColor(Palette.ink));
    if (_web.platform case final AndroidWebViewController android) {
      unawaited(android.setMediaPlaybackRequiresUserGesture(false));
    }
  }

  static const _origin = 'https://djoutik.app/';

  static String _page(String key) =>
      '''
<!DOCTYPE html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
#p{position:absolute;inset:0;width:100%;height:100%;border:0}</style></head>
<body><div id="p"></div><script>
function onYouTubeIframeAPIReady(){new YT.Player('p',{videoId:${jsonEncode(key)},
host:'https://www.youtube-nocookie.com',
playerVars:{autoplay:1,playsinline:1,rel:0,fs:0,iv_load_policy:3,origin:'https://djoutik.app'},
events:{onReady:function(e){App.postMessage('ready');e.target.playVideo()},
onError:function(){App.postMessage('error')},
onStateChange:function(e){if(e.data===0)App.postMessage('end')}}})}
</script><script src="https://www.youtube.com/iframe_api" onerror="App.postMessage('error')"></script>
</body></html>''';

  void _on(String event) {
    if (!mounted) return;
    switch (event) {
      case 'ready':
        setState(() => _ready = true);
      case 'error':
        setState(() => _failed = true);
      case 'end':
        unawaited(Navigator.of(context).maybePop());
    }
  }

  @override
  void dispose() {
    Playback.active = false;
    unawaited(SystemChrome.setPreferredOrientations(const []));
    super.dispose();
  }

  void _openYouTube() => unawaited(
    launchUrl(
      Uri.https('www.youtube.com', '/watch', {'v': widget.videoKey}),
      mode: LaunchMode.externalApplication,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Palette.ink,
    appBar:
        !context.wide &&
            MediaQuery.orientationOf(context) == Orientation.landscape
        ? null
        : AppBar(
            backgroundColor: Palette.ink,
            title: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
    body: Center(
      child: _failed
          ? EmptyState(
              icon: Icons.smart_display_outlined,
              title: context.tr(
                'This trailer only plays on YouTube',
                'Cette bande-annonce ne se lit que sur YouTube',
              ),
              action: FilledButton(
                style: lightButton,
                onPressed: _openYouTube,
                child: Text(context.tr('Open YouTube', 'Ouvrir YouTube')),
              ),
            )
          : AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WebViewWidget(controller: _web),
                  if (!_ready)
                    const ColoredBox(
                      color: Palette.ink,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
    ),
  );
}
