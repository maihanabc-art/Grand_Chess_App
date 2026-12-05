import 'dart:async';
import 'dart:math';

import 'package:chess/chess.dart' as chess;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const GrandChessApp());
}

const Color _green = Color(0xFF557C63);
const Color _darkGreen = Color(0xFF294638);
const Color _cream = Color(0xFFF0DCC0);
const Color _wood = Color(0xFFB58863);
const Color _ink = Color(0xFF17231D);

class GrandChessApp extends StatefulWidget {
  const GrandChessApp({super.key});

  @override
  State<GrandChessApp> createState() => _GrandChessAppState();
}

class _GrandChessAppState extends State<GrandChessApp> {
  ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _themeMode =
          prefs.getBool('darkMode') == false ? ThemeMode.light : ThemeMode.dark;
    });
  }

  Future<void> _toggleTheme() async {
    final newMode =
        _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;

    setState(() {
      _themeMode = newMode;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('darkMode', newMode == ThemeMode.dark);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Grand Chess',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(seedColor: _green),
        scaffoldBackgroundColor: const Color(0xFFF3F4EF),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF3F4EF),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _green,
          brightness: Brightness.dark,
          surface: const Color(0xFF19251F),
        ),
        scaffoldBackgroundColor: const Color(0xFF101813),
        cardColor: const Color(0xFF1B2921),
      ),
      home: ChessHomePage(onToggleTheme: _toggleTheme),
    );
  }
}

enum PlayMode { local, computer }

enum Difficulty { beginner, easy, medium, hard }

class ChessHomePage extends StatefulWidget {
  const ChessHomePage({
    super.key,
    required this.onToggleTheme,
  });

  final VoidCallback onToggleTheme;

  @override
  State<ChessHomePage> createState() => _ChessHomePageState();
}

class _ChessHomePageState extends State<ChessHomePage>
    with WidgetsBindingObserver {
  chess.Chess game = chess.Chess();

  PlayMode mode = PlayMode.computer;
  Difficulty difficulty = Difficulty.easy;

  bool humanIsWhite = true;
  bool flipped = false;
  bool paused = false;
  bool showCoordinates = true;
  bool soundOn = true;
  bool clockStarted = false;
  bool aiThinking = false;

  String? selectedSquare;
  String? lastFrom;
  String? lastTo;

  List<String> legalTargets = [];
  final List<String> redoMoves = [];

  Timer? clockTimer;

  int whiteSeconds = 300;
  int blackSeconds = 300;

  String statusMessage = 'White to move';

  static const Map<String, String> pieceGlyphs = {
    'wk': '♔',
    'wq': '♕',
    'wr': '♖',
    'wb': '♗',
    'wn': '♘',
    'wp': '♙',
    'bk': '♚',
    'bq': '♛',
    'br': '♜',
    'bb': '♝',
    'bn': '♞',
    'bp': '♟',
  };

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    clockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _tick(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clockTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (mounted) {
        setState(() {
          paused = true;
        });
      }
    }
  }

  bool get isWhiteTurn => game.turn == chess.Color.WHITE;

  bool get isFinished =>
      game.game_over || whiteSeconds <= 0 || blackSeconds <= 0;

  String get turnName => isWhiteTurn ? 'White' : 'Black';

  void _tick() {
    if (!mounted || !clockStarted || paused || isFinished) return;

    setState(() {
      if (isWhiteTurn) {
        whiteSeconds = max(0, whiteSeconds - 1);
      } else {
        blackSeconds = max(0, blackSeconds - 1);
      }

      if (whiteSeconds == 0) {
        statusMessage = 'Black wins on time';
      } else if (blackSeconds == 0) {
        statusMessage = 'White wins on time';
      }
    });
  }

  String _squareName(int file, int rank) {
    return '${String.fromCharCode(97 + file)}${rank + 1}';
  }

  Future<void> _selectOrMove(String square) async {
    if (paused || isFinished || aiThinking) return;

    if (mode == PlayMode.computer && isWhiteTurn != humanIsWhite) {
      return;
    }

    if (selectedSquare != null && legalTargets.contains(square)) {
      await _makeMove(selectedSquare!, square);
      return;
    }

    final piece = game.get(square);

    if (piece == null || piece.color != game.turn) {
      setState(() {
        selectedSquare = null;
        legalTargets = [];
      });
      return;
    }

    final moves = game.moves({
      'square': square,
      'verbose': true,
    });

    setState(() {
      selectedSquare = square;
      legalTargets =
          moves.map<String>((move) => move['to'] as String).toSet().toList();
    });
  }

  Future<void> _makeMove(
    String from,
    String to, {
    String promotion = 'q',
  }) async {
    if (paused || isFinished || aiThinking) return;

    final before = game.copy();
    final piece = game.get(from);

    if (piece == null) return;

    final moveData = <String, dynamic>{
      'from': from,
      'to': to,
    };

    // Correct piece-type reference for chess 0.8.1.
    if (piece.type == chess.PieceType.PAWN &&
        (to.endsWith('8') || to.endsWith('1'))) {
      final selectedPromotion = await _choosePromotion();

      if (!mounted) return;

      promotion = selectedPromotion ?? 'q';
      moveData['promotion'] = promotion;
    }

    final success = game.move(moveData);

    if (!success) return;

    final history = game.san_moves();
    final san = history.isNotEmpty ? (history.last ?? '') : '';

    final isCapture = before.get(to) != null ||
        (piece.type == chess.PieceType.PAWN && from[0] != to[0]);

    HapticFeedback.selectionClick();

    setState(() {
      clockStarted = true;
      selectedSquare = null;
      legalTargets = [];
      lastFrom = from;
      lastTo = to;
      redoMoves.clear();
      statusMessage = _gameStatus();
    });

    if (soundOn) {
      SystemSound.play(
        isCapture ? SystemSoundType.alert : SystemSoundType.click,
      );
    }

    if (isFinished) return;

    if (mode == PlayMode.computer &&
        game.turn != (humanIsWhite ? chess.Color.WHITE : chess.Color.BLACK)) {
      _computerMove();
    }

    if (san == 'O-O' || san == 'O-O-O') {
      // Castling is handled by the chess rules engine.
    }
  }

  Future<String?> _choosePromotion() async {
    return showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Promote pawn'),
          content: Wrap(
            spacing: 8,
            children: [
              for (final item in [
                ('q', 'Queen'),
                ('r', 'Rook'),
                ('b', 'Bishop'),
                ('n', 'Knight'),
              ])
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(context, item.$1);
                  },
                  child: Text(item.$2),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _computerMove() async {
    if (!mounted || game.game_over || paused) return;

    setState(() {
      aiThinking = true;
    });

    await Future<void>.delayed(
      const Duration(milliseconds: 450),
    );

    if (!mounted) return;

    if (game.game_over || paused) {
      setState(() {
        aiThinking = false;
      });
      return;
    }

    final moves = game.moves({
      'verbose': true,
    });

    if (moves.isEmpty) {
      setState(() {
        aiThinking = false;
        statusMessage = _gameStatus();
      });
      return;
    }

    // Lightweight legal-move opponent.
    // This is not Stockfish or a professional chess engine.
    final scored = moves.map<Map<String, dynamic>>((move) {
      final target = game.get(move['to'] as String);

      final score = target == null ? 0 : _pieceValue(target.type);

      return {
        'move': move,
        'score': score,
      };
    }).toList();

    scored.sort(
      (a, b) => (b['score'] as int).compareTo(a['score'] as int),
    );

    final poolSize = switch (difficulty) {
      Difficulty.beginner => scored.length,
      Difficulty.easy => min(5, scored.length),
      Difficulty.medium => min(3, scored.length),
      Difficulty.hard => min(2, scored.length),
    };

    final pool = scored.take(poolSize).toList();

    final chosen = pool[Random().nextInt(pool.length)]['move'] as Map;

    final from = chosen['from'] as String;
    final to = chosen['to'] as String;
    final promotion = chosen['promotion'] as String? ?? 'q';

    final success = game.move({
      'from': from,
      'to': to,
      'promotion': promotion,
    });

    if (!mounted) return;

    setState(() {
      aiThinking = false;

      if (success) {
        lastFrom = from;
        lastTo = to;
      }

      statusMessage = _gameStatus();
    });
  }

  int _pieceValue(chess.PieceType type) {
    if (type == chess.PieceType.QUEEN) return 9;
    if (type == chess.PieceType.ROOK) return 5;

    if (type == chess.PieceType.BISHOP || type == chess.PieceType.KNIGHT) {
      return 3;
    }

    if (type == chess.PieceType.PAWN) return 1;

    return 0;
  }

  String _gameStatus() {
    if (game.in_checkmate) {
      return 'Checkmate — ${isWhiteTurn ? 'Black' : 'White'} wins';
    }

    if (game.in_stalemate) {
      return 'Draw by stalemate';
    }

    if (game.in_threefold_repetition) {
      return 'Draw by threefold repetition';
    }

    if (game.insufficient_material) {
      return 'Draw — insufficient material';
    }

    if (game.in_draw) {
      return 'Draw';
    }

    if (game.in_check) {
      return '$turnName is in check';
    }

    return '$turnName to move';
  }

  String _encodeMove(Map<dynamic, dynamic>? move) {
    if (move == null) return '';

    return '${move['from']},${move['to']},${move['promotion'] ?? ''}';
  }

  void _undo() {
    if (game.history.isEmpty || aiThinking) return;

    setState(() {
      final lastMove = game.undo();

      if (mode == PlayMode.computer) {
        final humanMove = game.history.isNotEmpty ? game.undo() : null;

        if (humanMove != null && lastMove != null) {
          redoMoves.add(
            '${_encodeMove(humanMove)}|${_encodeMove(lastMove)}',
          );
        } else if (lastMove != null) {
          redoMoves.add(_encodeMove(lastMove));
        }
      } else if (lastMove != null) {
        redoMoves.add(_encodeMove(lastMove));
      }

      selectedSquare = null;
      legalTargets = [];
      lastFrom = null;
      lastTo = null;

      statusMessage = _gameStatus();

      if (game.history.isEmpty) {
        clockStarted = false;
      }
    });
  }

  void _redo() {
    if (redoMoves.isEmpty || isFinished || aiThinking) return;

    final sequence = redoMoves.removeLast().split('|');
    var moved = false;

    for (final encoded in sequence) {
      final data = encoded.split(',');

      if (data.length < 2) continue;

      final success = game.move({
        'from': data[0],
        'to': data[1],
        if (data.length > 2 && data[2].isNotEmpty) 'promotion': data[2],
      });

      if (!success) break;

      moved = true;
      lastFrom = data[0];
      lastTo = data[1];
    }

    if (moved) {
      setState(() {
        clockStarted = true;
        statusMessage = _gameStatus();
      });
    }
  }

  void _newGame({PlayMode? newMode}) {
    setState(() {
      game = chess.Chess();

      if (newMode != null) {
        mode = newMode;
      }

      selectedSquare = null;
      legalTargets = [];
      lastFrom = null;
      lastTo = null;

      redoMoves.clear();

      whiteSeconds = 300;
      blackSeconds = 300;

      clockStarted = false;
      paused = false;
      aiThinking = false;

      statusMessage = 'White to move';
    });
  }

  String _formatTime(int seconds) {
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
  }

  String _pieceAt(String square) {
    final piece = game.get(square);

    if (piece == null) return '';

    final color = piece.color == chess.Color.WHITE ? 'w' : 'b';

    // Correct PieceType references.
    final type = piece.type == chess.PieceType.KING
        ? 'k'
        : piece.type == chess.PieceType.QUEEN
            ? 'q'
            : piece.type == chess.PieceType.ROOK
                ? 'r'
                : piece.type == chess.PieceType.BISHOP
                    ? 'b'
                    : piece.type == chess.PieceType.KNIGHT
                        ? 'n'
                        : 'p';

    return pieceGlyphs['$color$type'] ?? '';
  }

  Color _pieceColor(String square) {
    final piece = game.get(square);

    if (piece == null) {
      return Colors.transparent;
    }

    return piece.color == chess.Color.WHITE
        ? const Color(0xFFFFF8E9)
        : const Color(0xFF202820);
  }

  Widget _buildBoard(double maxWidth) {
    final boardSize = min(maxWidth, 720.0);

    return SizedBox(
      width: boardSize,
      height: boardSize,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 64,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
        ),
        itemBuilder: (context, index) {
          final visualRank = index ~/ 8;
          final visualFile = index % 8;

          final file = flipped ? 7 - visualFile : visualFile;
          final rank = flipped ? visualRank : 7 - visualRank;

          final square = _squareName(file, rank);

          final isLight = (file + rank).isEven;
          final isSelected = selectedSquare == square;
          final isTarget = legalTargets.contains(square);
          final isLast = lastFrom == square || lastTo == square;

          final squarePiece = game.get(square);

          final isCheckedKing = game.in_check &&
              squarePiece?.type == chess.PieceType.KING &&
              squarePiece?.color == game.turn;

          final base =
              isLight ? const Color(0xFFF0DCC0) : const Color(0xFFB58863);

          final background = isCheckedKing
              ? const Color(0xFFE36B63)
              : isSelected
                  ? const Color(0xFFE7D35A)
                  : isLast
                      ? const Color(0xFFD7D16B)
                      : base;

          final glyph = _pieceAt(square);

          return GestureDetector(
            onTap: () => _selectOrMove(square),
            child: DragTarget<String>(
              onWillAcceptWithDetails: (details) {
                return !paused &&
                    !isFinished &&
                    !aiThinking &&
                    selectedSquare != null &&
                    legalTargets.contains(square);
              },
              onAcceptWithDetails: (details) {
                _makeMove(details.data, square);
              },
              builder: (context, candidate, rejected) {
                return Draggable<String>(
                  data: square,
                  maxSimultaneousDrags:
                      glyph.isEmpty || isFinished || paused ? 0 : 1,
                  feedback: Material(
                    color: Colors.transparent,
                    child: Text(
                      glyph,
                      style: TextStyle(
                        fontSize: boardSize / 10,
                        color: _pieceColor(square),
                        shadows: const [
                          Shadow(
                            color: Colors.black54,
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ),
                  childWhenDragging: const SizedBox.expand(),
                  child: Container(
                    color: background,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (isTarget)
                          Container(
                            width:
                                glyph.isEmpty ? boardSize / 7 : boardSize / 3.2,
                            height:
                                glyph.isEmpty ? boardSize / 7 : boardSize / 3.2,
                            decoration: const BoxDecoration(
                              color: Color(0x88344F3D),
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (glyph.isNotEmpty)
                          FittedBox(
                            fit: BoxFit.contain,
                            child: Text(
                              glyph,
                              style: TextStyle(
                                fontSize: boardSize / 9,
                                color: _pieceColor(square),
                                shadows: [
                                  Shadow(
                                    color: Colors.black.withOpacity(0.45),
                                    blurRadius: 2,
                                    offset: const Offset(1, 2),
                                  ),
                                  if (_pieceColor(square).computeLuminance() >
                                      0.7)
                                    const Shadow(
                                      color: Colors.black54,
                                      blurRadius: 1,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        if (showCoordinates && visualFile == 0)
                          Positioned(
                            left: 3,
                            top: 2,
                            child: Text(
                              '${rank + 1}',
                              style: TextStyle(
                                fontSize: boardSize / 55,
                                fontWeight: FontWeight.bold,
                                color: isLight ? _wood : _cream,
                              ),
                            ),
                          ),
                        if (showCoordinates && visualRank == 7)
                          Positioned(
                            right: 3,
                            bottom: 1,
                            child: Text(
                              String.fromCharCode(97 + file),
                              style: TextStyle(
                                fontSize: boardSize / 55,
                                fontWeight: FontWeight.bold,
                                color: isLight ? _wood : _cream,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _panel({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(context).dividerColor.withOpacity(.25),
        ),
      ),
      child: child,
    );
  }

  Widget _playerTile({
    required String name,
    required bool white,
    required int seconds,
    required bool active,
  }) {
    return _panel(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 10,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor:
                white ? const Color(0xFFF0DCC0) : const Color(0xFF27342C),
            child: Icon(
              Icons.person,
              color: white ? _ink : Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: active ? _green.withOpacity(.2) : Colors.black12,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: active ? _green : Colors.transparent,
              ),
            ),
            child: Text(
              _formatTime(seconds),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: seconds < 30 ? Colors.redAccent : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gameInfoPanel() {
    final moves = game.san_moves();
    final rows = <Widget>[];

    for (var i = 0; i < moves.length; i += 2) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(
            vertical: 5,
            horizontal: 8,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '${(i ~/ 2) + 1}.',
                  style: TextStyle(
                    color: Theme.of(context).hintColor,
                  ),
                ),
              ),
              Expanded(child: Text(moves[i] ?? '')),
              Expanded(
                child: Text(
                  i + 1 < moves.length ? (moves[i + 1] ?? '') : '',
                ),
              ),
            ],
          ),
        ),
      );
    }

    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Move history',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy PGN',
                onPressed: _copyPgn,
                icon: const Icon(Icons.copy, size: 19),
              ),
            ],
          ),
          const Divider(),
          SizedBox(
            height: 190,
            child: moves.isEmpty
                ? Center(
                    child: Text(
                      'Moves will appear here',
                      style: TextStyle(
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                  )
                : ListView(children: rows),
          ),
          const Divider(),
          Text(
            'Position (FEN)',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).hintColor,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            game.fen,
            style: const TextStyle(
              fontSize: 11,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _copyFen,
            icon: const Icon(Icons.content_copy, size: 16),
            label: const Text('Copy FEN'),
          ),
        ],
      ),
    );
  }

  Future<void> _copyPgn() async {
    await Clipboard.setData(
      ClipboardData(text: game.pgn()),
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PGN copied to clipboard')),
    );
  }

  Future<void> _copyFen() async {
    await Clipboard.setData(
      ClipboardData(text: game.fen),
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('FEN copied to clipboard')),
    );
  }

  Widget _controls(bool compact) {
    return Wrap(
      alignment: compact ? WrapAlignment.center : WrapAlignment.start,
      spacing: 8,
      runSpacing: 8,
      children: [
        _controlButton(Icons.undo, 'Undo', _undo),
        _controlButton(
          Icons.redo,
          'Redo',
          _redo,
          disabled: redoMoves.isEmpty,
        ),
        _controlButton(
          Icons.flip,
          'Flip',
          () {
            setState(() {
              flipped = !flipped;
            });
          },
        ),
        _controlButton(
          paused ? Icons.play_arrow : Icons.pause,
          paused ? 'Resume' : 'Pause',
          () {
            setState(() {
              paused = !paused;
            });

            if (!paused &&
                mode == PlayMode.computer &&
                game.turn !=
                    (humanIsWhite ? chess.Color.WHITE : chess.Color.BLACK)) {
              _computerMove();
            }
          },
          disabled: isFinished,
        ),
        _controlButton(
          Icons.refresh,
          'New game',
          _confirmNewGame,
        ),
      ],
    );
  }

  Widget _controlButton(
    IconData icon,
    String label,
    VoidCallback onPressed, {
    bool disabled = false,
  }) {
    return OutlinedButton.icon(
      onPressed: disabled ? null : onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 10,
        ),
      ),
    );
  }

  Future<void> _confirmNewGame() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Start a new game?'),
          content: const Text(
            'The current game will be replaced.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('New game'),
            ),
          ],
        );
      },
    );

    if (ok == true && mounted) {
      _newGame();
    }
  }

  Widget _settingsRow() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<PlayMode>(
          segments: const [
            ButtonSegment(
              value: PlayMode.computer,
              label: Text('Vs Computer'),
              icon: Icon(Icons.smart_toy_outlined),
            ),
            ButtonSegment(
              value: PlayMode.local,
              label: Text('Two Players'),
              icon: Icon(Icons.people_outline),
            ),
          ],
          selected: {mode},
          onSelectionChanged: (value) {
            _newGame(newMode: value.first);
          },
          showSelectedIcon: false,
        ),
        if (mode == PlayMode.computer)
          DropdownButton<Difficulty>(
            value: difficulty,
            onChanged: (value) {
              setState(() {
                difficulty = value ?? difficulty;
              });
            },
            items: Difficulty.values.map((d) {
              return DropdownMenuItem(
                value: d,
                child: Text(
                  'AI: ${d.name[0].toUpperCase()}${d.name.substring(1)}',
                ),
              );
            }).toList(),
          ),
        IconButton(
          tooltip: 'Toggle theme',
          onPressed: widget.onToggleTheme,
          icon: const Icon(Icons.contrast),
        ),
        IconButton(
          tooltip: 'Coordinates',
          onPressed: () {
            setState(() {
              showCoordinates = !showCoordinates;
            });
          },
          icon: Icon(
            showCoordinates ? Icons.grid_on : Icons.grid_off,
          ),
        ),
        IconButton(
          tooltip: 'Sound',
          onPressed: () {
            setState(() {
              soundOn = !soundOn;
            });
          },
          icon: Icon(
            soundOn ? Icons.volume_up : Icons.volume_off,
          ),
        ),
      ],
    );
  }

  Widget _boardColumn(double width) {
    final boardWidth = min(width, 720.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _playerTile(
          name:
              mode == PlayMode.computer && humanIsWhite ? 'Computer' : 'Black',
          white: false,
          seconds: blackSeconds,
          active: !isWhiteTurn && clockStarted && !paused,
        ),
        const SizedBox(height: 8),
        _buildBoard(boardWidth),
        const SizedBox(height: 8),
        _playerTile(
          name: mode == PlayMode.computer && humanIsWhite ? 'You' : 'White',
          white: true,
          seconds: whiteSeconds,
          active: isWhiteTurn && clockStarted && !paused,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.workspace_premium,
              color: Color(0xFFC8A65B),
            ),
            SizedBox(width: 9),
            Text(
              'GRAND CHESS',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Instructions',
            onPressed: _showInstructions,
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1050;
          final medium = constraints.maxWidth >= 700;

          final horizontal = constraints.maxWidth < 500 ? 10.0 : 22.0;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1500),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontal,
                  10,
                  horizontal,
                  28,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _settingsRow(),
                    const SizedBox(height: 14),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 245,
                            child: Column(
                              children: [
                                _panel(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'GAME STATUS',
                                        style: TextStyle(
                                          fontSize: 12,
                                          letterSpacing: 1.2,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        statusMessage,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (aiThinking)
                                        const Padding(
                                          padding: EdgeInsets.only(top: 10),
                                          child: LinearProgressIndicator(),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                _panel(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'GAME TOOLS',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      _controls(false),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Center(
                              child: _boardColumn(
                                min(
                                  constraints.maxWidth - 600,
                                  720,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 18),
                          SizedBox(
                            width: 285,
                            child: _gameInfoPanel(),
                          ),
                        ],
                      )
                    else ...[
                      _panel(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.circle,
                              size: 10,
                              color: _green,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                statusMessage,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (aiThinking)
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: _boardColumn(
                          min(
                            constraints.maxWidth - horizontal * 2,
                            medium ? 620 : constraints.maxWidth - 20,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _controls(true),
                      const SizedBox(height: 12),
                      _gameInfoPanel(),
                    ],
                    if (isFinished) ...[
                      const SizedBox(height: 14),
                      _panel(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.emoji_events,
                              color: Color(0xFFC8A65B),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                statusMessage,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            FilledButton(
                              onPressed: () => _newGame(),
                              child: const Text('Play again'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Text(
                      'GRAND CHESS  •  Play thoughtfully.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).hintColor,
                        fontSize: 11,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showInstructions() {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('How to play'),
          content: const SingleChildScrollView(
            child: Text(
              'Select a piece to see its legal destinations, then select '
              'a highlighted square. You can also drag a piece to a legal square.\n\n'
              'The chess rules engine validates moves and handles check, '
              'checkmate, stalemate, castling, en passant, promotion and draw conditions.\n\n'
              'Use Undo to take back moves, Flip to rotate the board, '
              'and Copy PGN/FEN to export the game or position.\n\n'
              'The built-in computer opponent is a lightweight '
              'capture-prioritizing legal-move bot, not Stockfish. '
              'For stronger play, a separate Stockfish integration is required.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}
