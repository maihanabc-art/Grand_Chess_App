import 'package:flutter_test/flutter_test.dart';
import 'package:chess/chess.dart' as chess;

void main() {
  group('Chess rules engine integration', () {
    test('starts from the standard position with 20 legal moves', () {
      final game = chess.Chess();
      expect(game.moves().length, 20);
      expect(game.game_over, isFalse);
    });

    test('rejects an illegal move and accepts a legal move', () {
      final game = chess.Chess();
      expect(game.move({'from': 'e2', 'to': 'e5'}), isFalse);
      expect(game.move({'from': 'e2', 'to': 'e4'}), isTrue);
      expect(game.get('e4'), isNotNull);
    });

    test('supports undo and FEN restoration', () {
      final game = chess.Chess();
      final start = game.fen;
      expect(game.move('e4'), isTrue);
      expect(game.undo(), isNotNull);
      expect(game.fen, start);
    });

    test('detects checkmate', () {
      final game = chess.Chess();
      for (final san in ['f3', 'e5', 'g4', 'Qh4#']) {
        expect(game.move(san), isTrue);
      }
      expect(game.in_checkmate, isTrue);
      expect(game.game_over, isTrue);
    });
  });
}
