import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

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

/// Fond uni.
class Halo extends StatelessWidget {
  final Widget child;
  const Halo({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [bg, bg, bg],
            stops: [0, 0.22, 0.55],
          ),
        ),
        child: SafeArea(child: child),
      );
}

class PuzzlePage extends StatefulWidget {
  const PuzzlePage({super.key});
  @override
  State<PuzzlePage> createState() => _PuzzlePageState();
}

class _PuzzlePageState extends State<PuzzlePage> {
  static const shuffleMoves = 10; // difficulté
  final tiles = [1, 2, 3, 4, 5, 6, 7, 8, 0]; // 0 = case vide
  bool won = false;
  int taps = 0;
  DateTime lastTap = DateTime(0);

  @override
  void initState() {
    super.initState();
    shuffle();
  }

  bool adjacent(int a, int b) =>
      (a ~/ 3 - b ~/ 3).abs() + (a % 3 - b % 3).abs() == 1;

  bool get solved => List.generate(8, (i) => tiles[i] == i + 1).every((ok) => ok);

  void swap(int a, int b) {
    final t = tiles[a];
    tiles[a] = tiles[b];
    tiles[b] = t;
  }

  /// Mélange par coups valides : toujours résoluble.
  void shuffle() {
    final random = Random();
    do {
      var previous = -1;
      for (var n = 0; n < shuffleMoves; n++) {
        final empty = tiles.indexOf(0);
        final options = [
          for (var i = 0; i < 9; i++)
            if (adjacent(i, empty) && i != previous) i
        ];
        swap(empty, options[random.nextInt(options.length)]);
        previous = empty;
      }
    } while (solved);
  }

  void move(int i) {
    final empty = tiles.indexOf(0);
    if (won || !adjacent(i, empty)) return;
    setState(() => swap(i, empty));
    if (solved) win();
  }

  Future<void> win() async {
    if (won) return;
    setState(() => won = true);
    await Future.delayed(const Duration(seconds: 2));
    final file = await videoFile();
    if (!mounted || !await file.exists() || !mounted) return;
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => VideoPage(file: file)));
    if (!mounted) return;
    setState(() {
      won = false;
      shuffle();
    });
  }

  /// 5 appuis rapides sur le titre : page secrète.
  void titleTap() {
    final now = DateTime.now();
    taps = now.difference(lastTap) < const Duration(milliseconds: 600)
        ? taps + 1
        : 1;
    lastTap = now;
    if (taps >= 5) {
      taps = 0;
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => const SecretPage()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Halo(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: titleTap,
              onLongPress: win, // secours : passe le niveau
              child: const Text('Puzzle',
                  style: TextStyle(
                      fontFamily: 'SpaceGrotesk',
                      fontWeight: FontWeight.w700,
                      fontSize: 36)),
            ),
            const SizedBox(height: 8),
            Text(won ? 'Bravo, niveau terminé !' : 'Remets les chiffres dans l\u2019ordre'),
            const SizedBox(height: 32),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: AspectRatio(
                aspectRatio: 1,
                child: GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < 9; i++)
                      tiles[i] == 0
                          ? Container(
                              decoration: BoxDecoration(
                                  color: card,
                                  borderRadius: BorderRadius.circular(18)))
                          : GestureDetector(
                              onTap: () => move(i),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [brandTop, brandBottom],
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Text('${tiles[i]}',
                                    style: const TextStyle(
                                        fontFamily: 'SpaceGrotesk',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 32)),
                              ),
                            ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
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

  Future<void> import() async {
    setState(() => busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.video);
      final path = result?.files.single.path;
      if (path != null) {
        await File(path).copy((await videoFile()).path);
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
                onPressed: import,
                child: const Text('Importer la vidéo',
                    style: TextStyle(color: Colors.white)),
              ),
          ],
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
    controller.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      controller.play();
    });
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    controller.dispose();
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
