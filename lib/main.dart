import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

// Couleurs basiques
const brandTop = Colors.blue;
const brandBottom = Colors.blue;
const bg = Color(0xFF121212);
const card = Color(0xFF1E1E1E);

Future<File> videoFile() async {
  final dir = await getApplicationDocumentsDirectory();
  return File('${dir.path}/video.mp4');
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(MaterialApp(
    title: 'Puzzle Test',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: bg,
      textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Inter'),
    ),
    home: const PuzzlePage(),
  ));
}

Future<File> imageFile() async {
  final dir = await getApplicationDocumentsDirectory();
  return File('${dir.path}/puzzle_image');
}

class PuzzlePage extends StatefulWidget {
  const PuzzlePage({super.key});
  @override
  State<PuzzlePage> createState() => _PuzzlePageState();
}

class _PuzzlePageState extends State<PuzzlePage> {
  static const cols = 3, rows = 4; // difficulté
  final tiles = List.generate(cols * rows, (i) => i);
  ImageProvider image = const AssetImage('assets/puzzle.png');
  int? selected;
  bool won = false;
  int taps = 0;
  DateTime lastTap = DateTime(0);

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    shuffle();
    loadImage();
  }

  Future<void> loadImage() async {
    final file = await imageFile();
    final exists = await file.exists();
    if (!mounted) return;
    imageCache.clear();
    imageCache.clearLiveImages();
    setState(() => image = exists
        ? FileImage(file, scale: 1 + Random().nextDouble() / 1000)
        : const AssetImage('assets/puzzle.png') as ImageProvider);
  }

  bool get solved => List.generate(tiles.length, (i) => tiles[i] == i).every((ok) => ok);

  /// Aucune pièce n'est à sa place au départ.
  void shuffle() {
    do {
      tiles.shuffle();
    } while (List.generate(tiles.length, (i) => tiles[i] == i).contains(true));
  }

  void swap(int a, int b) {
    if (won || a == b) return;
    setState(() {
      final t = tiles[a];
      tiles[a] = tiles[b];
      tiles[b] = t;
      selected = null;
    });
    if (solved) win();
  }

  /// Toucher deux pièces les échange. 5 appuis en haut à gauche : page secrète.
  void tap(int i) {
    if (won) return;
    if (i == 0) {
      final now = DateTime.now();
      taps = now.difference(lastTap) < const Duration(milliseconds: 600)
          ? taps + 1
          : 1;
      lastTap = now;
      if (taps >= 5) {
        taps = 0;
        openSecret();
        return;
      }
    } else {
      taps = 0;
    }
    if (selected == null) {
      setState(() => selected = i);
    } else if (selected == i) {
      setState(() => selected = null);
    } else {
      swap(selected!, i);
    }
  }

  Future<void> openSecret() async {
    setState(() => selected = null);
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const SecretPage()));
    await loadImage();
    if (mounted) setState(shuffle);
  }

  Future<void> win() async {
    if (won) return;
    setState(() {
      // Image complète affichée avant les félicitations
      tiles.sort();
      selected = null;
      won = true;
    });
    await Future.delayed(const Duration(seconds: 2));
    final file = await videoFile();
    if (!mounted || !await file.exists() || !mounted) return;
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => RewardPage(file: file)));
    if (!mounted) return;
    setState(() {
      won = false;
      shuffle();
    });
  }

  Widget piece(int tile, double width, double height) {
    final c = tile % cols, r = tile ~/ cols;
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment(-1 + 2 * c / (cols - 1), -1 + 2 * r / (rows - 1)),
        minWidth: width,
        maxWidth: width,
        minHeight: height,
        maxHeight: height,
        child: Image(image: image, fit: BoxFit.cover),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / cols, h = box.maxHeight / rows;
        return Stack(
          children: [
            for (var i = 0; i < tiles.length; i++)
              Positioned(
                left: (i % cols) * w,
                top: (i ~/ cols) * h,
                width: w,
                height: h,
                child: DragTarget<int>(
                  onAcceptWithDetails: (d) => swap(d.data, i),
                  builder: (context, _, __) => Draggable<int>(
                    data: i,
                    maxSimultaneousDrags: won ? 0 : 1,
                    feedback: SizedBox(
                        width: w,
                        height: h,
                        child: piece(tiles[i], box.maxWidth, box.maxHeight)),
                    childWhenDragging: const ColoredBox(color: Colors.black),
                    child: GestureDetector(
                      onTap: () => tap(i),
                      // Secours : appui long en haut à droite
                      onLongPress: i == cols - 1 ? win : null,
                      child: Container(
                        foregroundDecoration: won
                            ? null
                            : BoxDecoration(
                                border: Border.all(
                                    color: selected == i
                                        ? Colors.white
                                        : Colors.black54,
                                    width: selected == i ? 4 : 0.5)),
                        child: piece(tiles[i], box.maxWidth, box.maxHeight),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

class SecretPage extends StatefulWidget {
  const SecretPage({super.key});
  @override
  State<SecretPage> createState() => _SecretPageState();
}

class _SecretPageState extends State<SecretPage> {
  String status = 'Vérification…';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final file = await videoFile();
    final text = await file.exists()
        ? 'Vidéo prête (${(await file.length() / 1048576).toStringAsFixed(1)} Mo)'
        : 'Aucune vidéo';
    if (mounted) setState(() => status = text);
  }

  Future<void> import(FileType type, Future<File> Function() target) async {
    setState(() => busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(type: type);
      final path = result?.files.single.path;
      if (path != null) {
        await File(path).copy((await target()).path);
        await FilePicker.platform.clearTemporaryFiles();
      }
      await refresh();
    } catch (e) {
      if (mounted) setState(() => status = 'Échec de l\u2019import : $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages secrets'), backgroundColor: bg),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(status),
            const SizedBox(height: 24),
            if (busy)
              const CircularProgressIndicator(color: brandTop)
            else
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: brandBottom),
                onPressed: () => import(FileType.video, videoFile),
                child: const Text('Importer la vidéo',
                    style: TextStyle(color: Colors.white)),
              ),
            const SizedBox(height: 16),
            if (!busy)
              OutlinedButton(
                onPressed: () => import(FileType.image, imageFile),
                child: const Text('Importer la photo du puzzle'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Félicitations animées, puis consigne casque et volume.
class RewardPage extends StatefulWidget {
  final File file;
  const RewardPage({super.key, required this.file});
  @override
  State<RewardPage> createState() => _RewardPageState();
}

class _RewardPageState extends State<RewardPage> {
  bool headset = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => headset = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    const titleStyle = TextStyle(
        fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w700, fontSize: 28);
    return Scaffold(
      body: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: headset
              ? Padding(
                  key: const ValueKey('headset'),
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.headphones, size: 72, color: brandTop),
                          SizedBox(width: 24),
                          Icon(Icons.volume_up, size: 72, color: brandTop),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const Text('Branche un casque et monte le volume',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 20)),
                      const SizedBox(height: 32),
                      FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: brandTop,
                            minimumSize: const Size(160, 52)),
                        onPressed: () => Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                                builder: (_) => VideoPage(file: widget.file))),
                        child: const Text('OK',
                            style:
                                TextStyle(color: Colors.white, fontSize: 18)),
                      ),
                    ],
                  ),
                )
              : TweenAnimationBuilder<double>(
                  key: const ValueKey('bravo'),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 1400),
                  curve: Curves.elasticOut,
                  builder: (_, value, child) =>
                      Transform.scale(scale: value, child: child),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.emoji_events, size: 140, color: Colors.amber),
                      SizedBox(height: 16),
                      Text('Félicitations !', style: titleStyle),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class VideoPage extends StatefulWidget {
  final File file;
  const VideoPage({super.key, required this.file});
  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  late final VideoPlayerController controller;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    controller = VideoPlayerController.file(widget.file);
    // Écran allumé tant que la vidéo tourne
    controller.addListener(
        () => WakelockPlus.toggle(enable: controller.value.isPlaying));
    controller.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      controller.play();
    });
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    controller.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      // Toucher l'écran : pause / lecture
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => controller.value.isPlaying
            ? controller.pause()
            : controller.play(),
        child: Center(
          child: controller.value.isInitialized
              ? AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller))
              : const CircularProgressIndicator(color: brandTop),
        ),
      ),
    );
  }
}
