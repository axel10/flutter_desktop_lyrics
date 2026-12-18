import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_desktop_lyrics/flutter_desktop_lyrics.dart';

void main() {
  test('DesktopLyrics.isLyricsWindow detects multi_window correctly', () {
    expect(DesktopLyrics.isLyricsWindow([]), isFalse);
    expect(DesktopLyrics.isLyricsWindow(['some_file.mp3']), isFalse);
    expect(
      DesktopLyrics.isLyricsWindow([
        'multi_window',
        '2',
        '{"type":"desktop_lyrics"}',
      ]),
      isTrue,
    );
  });

  test('DesktopLyricLine JSON serialization handles karaoke words and translation', () {
    final line = DesktopLyricLine(
      timestampMs: 1200,
      text: 'Hello world',
      translation: '你好世界',
      words: const [
        DesktopLyricWord(timestampMs: 1200, durationMs: 400, text: 'Hello '),
        DesktopLyricWord(timestampMs: 1600, durationMs: 500, text: 'world'),
      ],
    );

    final json = line.toJson();
    final restored = DesktopLyricLine.fromJson(json);

    expect(restored.text, 'Hello world');
    expect(restored.translation, '你好世界');
    expect(restored.isKaraoke, isTrue);
    expect(restored.isInterlude, isFalse);
    expect(restored.endTimestampMs, isNull);
    expect(restored.words?.length, 2);
    expect(restored.words?[1].durationMs, 500);
    expect(restored, equals(line));
  });

  test('DesktopLyricLine JSON serialization and equality handle interlude fields', () {
    const interlude = DesktopLyricLine(
      timestampMs: 10000,
      endTimestampMs: 18000,
      text: '',
      isInterlude: true,
    );

    final json = interlude.toJson();
    expect(json['isInterlude'], isTrue);
    expect(json['endTimestampMs'], 18000);

    final restored = DesktopLyricLine.fromJson(json);
    expect(restored, equals(interlude));
    expect(restored.isInterlude, isTrue);
    expect(restored.endTimestampMs, 18000);

    const otherEnd = DesktopLyricLine(
      timestampMs: 10000,
      endTimestampMs: 19000,
      text: '',
      isInterlude: true,
    );
    expect(restored == otherEnd, isFalse);
  });

  test('DesktopPlaybackState JSON serialization handles playbackSpeed and invalid values', () {
    const state = DesktopPlaybackState(
      isPlaying: true,
      positionMs: 15000,
      timestampMs: 1700000000000,
      playbackSpeed: 1.5,
      title: 'Song',
      artist: 'Artist',
    );

    final restored = DesktopPlaybackState.fromJson(state.toJson());
    expect(restored.playbackSpeed, 1.5);
    expect(restored.positionMs, 15000);
    expect(restored.isPlaying, isTrue);

    final fallbackNull = DesktopPlaybackState.fromJson({
      'isPlaying': false,
      'positionMs': 0,
      'timestampMs': 0,
    });
    expect(fallbackNull.playbackSpeed, 1.0);

    final fallbackZero = DesktopPlaybackState.fromJson({
      'isPlaying': false,
      'positionMs': 0,
      'timestampMs': 0,
      'playbackSpeed': 0.0,
    });
    expect(fallbackZero.playbackSpeed, 1.0);
  });

  group('computeDesktopInterludeDotsFrame', () {
    test('enters smoothly, lights dots sequentially, and exits with expand-then-shrink', () {
      const durationMs = 6000;

      // Start: opacity 0, first dot inactive
      final start = computeDesktopInterludeDotsFrame(
        elapsedMs: 0,
        durationMs: durationMs,
      );
      expect(start.groupOpacity, 0.0);
      expect(start.dots[0].opacity, closeTo(0.26, 0.001));
      expect(start.dots[1].opacity, closeTo(0.26, 0.001));
      expect(start.dots[2].opacity, closeTo(0.26, 0.001));

      // Midpoint of enter (180ms): groupOpacity in (0, 1)
      final entering = computeDesktopInterludeDotsFrame(
        elapsedMs: 180,
        durationMs: durationMs,
      );
      expect(entering.groupOpacity, greaterThan(0.0));
      expect(entering.groupOpacity, lessThan(1.0));

      // Mid-sequence (~3000ms): dot 0 is full, dot 2 not full yet
      final mid = computeDesktopInterludeDotsFrame(
        elapsedMs: 3000,
        durationMs: durationMs,
      );
      expect(mid.groupOpacity, 1.0);
      expect(mid.dots[0].opacity, 1.0);
      expect(mid.dots[2].opacity, lessThan(1.0));

      // Exit expand phase: exitDurationMs = min(560, 1500) = 560, exitStart = 5440
      final expand = computeDesktopInterludeDotsFrame(
        elapsedMs: 5550,
        durationMs: durationMs,
      );
      expect(expand.groupScale, greaterThan(1.0));
      expect(expand.groupOpacity, 1.0);

      // Exit shrink & fade phase
      final shrink = computeDesktopInterludeDotsFrame(
        elapsedMs: 5850,
        durationMs: durationMs,
      );
      expect(shrink.groupScale, lessThan(1.22));
      expect(shrink.groupOpacity, lessThan(1.0));
      expect(shrink.groupOpacity, greaterThan(0.0));

      // After end
      final ended = computeDesktopInterludeDotsFrame(
        elapsedMs: durationMs,
        durationMs: durationMs,
      );
      expect(ended.groupOpacity, 0.0);
      expect(ended.groupScale, 0.55);

      // Non-positive duration
      final invalid = computeDesktopInterludeDotsFrame(
        elapsedMs: 100,
        durationMs: 0,
      );
      expect(invalid.groupOpacity, 0.0);
    });
  });

  testWidgets('DesktopLyricsView renders DesktopInterludeDotsWidget for interlude lines',
      (WidgetTester tester) async {
    const interludeLine = DesktopLyricLine(
      timestampMs: 10000,
      endTimestampMs: 18000,
      text: '',
      translation: 'should be hidden',
      isInterlude: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 150,
            child: DesktopLyricsView(
              currentLine: interludeLine,
              playbackState: const DesktopPlaybackState(
                isPlaying: false,
                positionMs: 13000,
                timestampMs: 0,
              ),
              style: const DesktopLyricsStyle(),
              isLocked: true,
              onAction: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopInterludeDotsWidget), findsOneWidget);
    expect(find.byType(AppleKaraokeLineWidget), findsNothing);
    expect(find.text('...'), findsNothing);
    expect(find.text('should be hidden'), findsNothing);
  });
}
