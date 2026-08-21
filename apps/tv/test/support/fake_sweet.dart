import 'dart:convert';

import 'package:sweet_tv/sweet_tv.dart';

/// A sweet.tv that answers from canned JSON and remembers what it was asked.
///
/// Small by hand rather than copied from the package's fixtures: the real
/// shapes are covered by that package's own tests, and what these need is a
/// couple of channels with known names.
class FakeSweet {
  FakeSweet({
    this.channels = const [],
    this.categories = const [],
    this.programmes = const [],
    this.fail = false,
  });

  /// `(id, name, nowPlaying, categoryIds)`
  final List<(int, String, String?, List<int>)> channels;

  /// `(id, title, order)`
  final List<(int, String, int)> categories;

  /// `(title, startSeconds, stopSeconds)`
  final List<(String, int, int)> programmes;

  /// Makes every request refuse, the way an unreachable service does.
  final bool fail;

  final List<SweetTvRequest> asked = [];

  SweetTvClient get client => SweetTvClient(
    send: call,
    device: const SweetDevice(uuid: 'test-uuid'),
  );

  Future<SweetTvResponse> call(SweetTvRequest request) async {
    asked.add(request);
    if (fail) return SweetTvResponse.text(statusCode: 503, body: '{}');

    if (request.url.path.endsWith('channel_list')) {
      return SweetTvResponse.text(
        statusCode: 200,
        body: jsonEncode({
          'channels': [
            for (final (id, name, now, cats) in channels)
              {
                'id': id,
                'slug': '$id-slug',
                'name': name,
                'icon_v2_url': 'http://static.test/$id.png',
                'available_without_auth': true,
                'catchup': false,
                'category': cats,
                'epg_now': ?now,
              },
          ],
          'categories': [
            for (final (id, title, order) in categories)
              {'id': id, 'title': title, 'order': order, 'slug': 'c$id'},
          ],
        }),
      );
    }

    if (request.url.path.contains('/tv/epg/')) {
      return SweetTvResponse.text(
        statusCode: 200,
        body: jsonEncode([
          for (final (title, start, stop) in programmes)
            {
              'id': start,
              'text': title,
              'time_start': start,
              'time_stop': stop,
              'available': true,
            },
        ]),
      );
    }

    if (request.url.path.endsWith('OpenStream.json')) {
      return SweetTvResponse.text(
        statusCode: 200,
        body: jsonEncode({
          'result': 'OK',
          'url': 'https://stitch.test/main.m3u8?c=1',
          'http_stream': {
            'host': {'address': 'stitch.test', 'port': 80},
            'url': '/main.m3u8?c=1',
          },
          'stream_id': 7,
          'update_interval': 300,
        }),
      );
    }

    return SweetTvResponse.text(statusCode: 404, body: '{}');
  }
}

/// A sweet.tv with nothing in it, for tests that are about playlists.
SweetTvClient emptySweet() => FakeSweet().client;
