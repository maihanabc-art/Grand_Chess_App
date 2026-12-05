# Grand Chess

A responsive Flutter chess application for Android, iOS, Windows, macOS, Linux and Flutter Web (Chrome/Edge).

## Features in this starter release

- Standard 8×8 chessboard with Unicode pieces and responsive sizing.
- Tap-to-select, legal-destination indicators, and drag/drop input.
- Legal moves and standard rules delegated to the `chess` Dart package: check, checkmate, stalemate, castling, en passant, promotion, repetition and draw detection.
- Local two-player and a lightweight computer opponent.
- Beginner/Easy/Medium/Hard move-selection settings (heuristic variety only; not engine-strength ratings).
- 5-minute clocks, pause/resume, undo/redo, board flip, coordinate toggle.
- SAN move list, PGN copy and FEN copy.
- Light/dark theme preference saved locally.
- Responsive desktop side panels and compact mobile/tablet layout.

## Important AI limitation

The bundled computer opponent is a small legal-move bot that prioritizes captures and chooses among candidate moves. It is **not Stockfish**, and the difficulty labels do not represent calibrated chess ratings. A production-strength AI requires a separately packaged Stockfish binary for native platforms and a compatible Stockfish WebAssembly worker for Flutter Web.

## Requirements

- Flutter SDK with Dart 3.3 or newer.
- Chrome or Edge for web testing; Android Studio/Android SDK for Android builds.

## Setup in VS Code

1. Extract the project folder.
2. Open the `grand_chess` folder in VS Code.
3. Open Terminal → New Terminal.
4. Run:

```bash
flutter doctor
flutter pub get
flutter run -d chrome
```

For Microsoft Edge:

```bash
flutter run -d edge
```

For Android, connect a device or start an emulator, then run:

```bash
flutter devices
flutter run
```

## Quality checks

```bash
dart format .
flutter analyze
flutter test
```

## Build outputs

Web:

```bash
flutter build web --release
```

Android APK:

```bash
flutter build apk --release
```

Windows (from Windows):

```bash
flutter config --enable-windows-desktop
flutter build windows --release
```

## Notes

- The chess rules library is documented at https://pub.dev/packages/chess.
- Clock is a simple 5-minute game clock without increment. It starts on the first move.
- The game state is currently kept in memory; completed-game archive, PGN import, FEN import, and full-strength Stockfish integration are future additions.
