import 'package:flutter_test/flutter_test.dart';
import 'package:shorttv/models/category_model.dart';
import 'package:shorttv/models/video_model.dart';
import 'package:shorttv/widgets/premium.dart';

// Pehle yahan Flutter ka default "counter" template test tha jo is app pe
// kabhi chal hi nahi sakta tha. Ab un cheezon ke tests jo sach mein toote the.
void main() {
  group('youtubeVideoId', () {
    test('handles every YouTube link format', () {
      expect(
        youtubeVideoId('https://www.youtube.com/watch?v=abc123XYZ'),
        'abc123XYZ',
      );
      expect(
        youtubeVideoId('https://youtu.be/abc123XYZ?si=share'),
        'abc123XYZ',
      );
      // Saved Shorts isi ki wajah se nahi chal rahe the
      expect(
        youtubeVideoId('https://youtube.com/shorts/abc123XYZ'),
        'abc123XYZ',
      );
      expect(
        youtubeVideoId(
          'https://www.youtube.com/shorts/abc123XYZ?feature=share',
        ),
        'abc123XYZ',
      );
      expect(
        youtubeVideoId('https://www.youtube.com/embed/abc123XYZ'),
        'abc123XYZ',
      );
      expect(youtubeVideoId('  https://youtu.be/abc123XYZ  '), 'abc123XYZ');
    });

    test('returns empty for junk instead of crashing', () {
      expect(youtubeVideoId(''), '');
      expect(youtubeVideoId('not a url'), '');
      expect(youtubeVideoId('https://youtube.com/'), '');
    });
  });

  group('VideoModel.fromJson', () {
    test('reads a normal backend movie', () {
      final v = VideoModel.fromJson({
        'id': 834,
        'name': 'Peddi',
        'url': 'https://youtu.be/x',
        'created_at': '2026-10-06T10:20:47.000000Z',
        'is_trending': true,
      });
      expect(v.id, 834);
      expect(v.isTrending, isTrue);
    });

    test(
      'survives string ids and missing fields (notifications, old saves)',
      () {
        final v = VideoModel.fromJson({'id': '42', 'name': null, 'url': 'u'});
        expect(v.id, 42);
        expect(v.name, '');
        expect(v.createdAt, '');
        expect(v.isTrending, isFalse);
      },
    );

    test('round-trips through toJson (saved favourites)', () {
      final v = VideoModel(
        id: 1,
        name: 'A',
        url: 'https://youtu.be/a',
        createdAt: '2026-01-01',
        isTrending: false,
      );
      final back = VideoModel.fromJson(v.toJson());
      expect(back.id, v.id);
      expect(back.url, v.url);
    });
  });

  group('Shorts category detection', () {
    test('matches Shorts by name or the old id, not look-alikes', () {
      expect(CategoryModel.isShortsCategory(56, 'Shorts'), isTrue);
      expect(CategoryModel.isShortsCategory(9, ' shorts '), isTrue);
      expect(CategoryModel.isShortsCategory(9, 'Short'), isTrue);
      expect(CategoryModel.isShortsCategory(53, 'Anything'), isTrue);
      expect(
        CategoryModel.isShortsCategory(46, 'Horror Short Movies'),
        isFalse,
      );
      expect(CategoryModel.isShortsCategory(9, 'Short Films'), isFalse);
    });
  });
}
