import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

const url = String.fromEnvironment(
  'URL',
  defaultValue: 'http://10.0.2.2:8899/movie/demo/s3cret/200.mkv',
);
const configs = [
  ('gpu', 'no', <String, String>{}),
  ('gpu', 'no', {'profile': 'fast', 'gpu-dumb-mode': 'yes'}),
  ('gpu', 'mediacodec-copy', <String, String>{}),
  ('gpu', 'mediacodec', <String, String>{}),
  ('mediacodec_embed', 'mediacodec', <String, String>{}),
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const MaterialApp(home: PlayerCheck()));
}

class PlayerCheck extends StatefulWidget {
  const PlayerCheck({super.key});

  @override
  State<PlayerCheck> createState() => _PlayerCheckState();
}

class _PlayerCheckState extends State<PlayerCheck> {
  VideoController? _controller;
  String _label = '';

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    for (final (i, (vo, hwdec, extra)) in configs.indexed) {
      final player = Player(
        configuration: const PlayerConfiguration(logLevel: MPVLogLevel.v),
      );
      player.stream.log.listen((l) {
        if (RegExp('vo|hwdec|vd|egl|gl').hasMatch(l.prefix) ||
            l.level == 'error' ||
            l.level == 'warn') {
          debugPrint('CHECK$i ${l.level} ${l.prefix}: ${l.text}');
        }
      });
      final controller = VideoController(
        player,
        configuration: VideoControllerConfiguration(vo: vo, hwdec: hwdec),
      );
      setState(() {
        _controller = controller;
        _label = '$i $vo $hwdec ${extra.keys.join(' ')}';
      });
      final native = player.platform as NativePlayer;
      for (final e in extra.entries) {
        await native.setProperty(e.key, e.value);
      }
      await player.open(Media(url));
      await Future<void>.delayed(const Duration(seconds: 9));
      debugPrint(
        'CHECK$i RESULT $_label current=${await native.getProperty('hwdec-current')} vo=${await native.getProperty('current-vo')} fps=${await native.getProperty('estimated-vf-fps')} pos=${player.state.position}',
      );
      setState(() => _controller = null);
      await player.dispose();
    }
    setState(() => _label = 'done');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Text(_label, style: const TextStyle(fontSize: 24)),
          if (_controller != null)
            SizedBox(
              height: 240,
              child: Video(
                key: ValueKey(_label),
                controller: _controller!,
                controls: NoVideoControls,
              ),
            ),
        ],
      ),
    ),
  );
}
