import 'dart:convert';
import 'dart:io';

import 'package:sweet_tv/sweet_tv.dart';
import 'package:test/test.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// A transport that answers from a table and remembers what it was asked.
class FakeSweet {
  FakeSweet(this.pages);

  /// Keyed by path.
  final Map<String, String> pages;
  final List<SweetTvRequest> asked = [];

  int status = 200;

  Future<SweetTvResponse> call(SweetTvRequest request) async {
    asked.add(request);
    final body = pages[request.url.path];
    if (body == null) {
      return SweetTvResponse.text(statusCode: 404, body: '{}');
    }
    return SweetTvResponse.text(statusCode: status, body: body);
  }
}

const _device = SweetDevice(uuid: 'fc2d836e-cbf5-421c-8383-dfa101f3a521');

/// The stream path the captured answer carries, read from the fixture so the
/// expectation below is not a second copy of it.
final _capturedPath =
    (jsonDecode(fixture('open-stream.json'))
            as Map<String, dynamic>)['http_stream']['url']
        as String;

void main() {
  group('the device that stands in for an account', () {
    test('spells itself as five numbers, not a name', () {
      expect(_device.header, '1;22;39;2;9.0.24');
    });

    test('a box that overrides one of them still reads back', () {
      const other = SweetDevice(uuid: 'x', version: '1.2.3', subType: 40);
      expect(other.header, '1;22;40;2;1.2.3');
    });
  });

  group('the channel list', () {
    late SweetCatalogue catalogue;
    late FakeSweet sweet;

    setUp(() async {
      sweet = FakeSweet({
        '/webapi/v2/public/ua-uk/free-tv/channel_list': fixture(
          'channel-list.json',
        ),
      });
      catalogue = await SweetTvClient(
        send: sweet.call,
        device: _device,
      ).channels();
    });

    test('asks the site, with the header it wants', () {
      expect(sweet.asked.single.method, 'GET');
      expect(sweet.asked.single.headers['x-device'], 'web');
    });

    test('reads a channel whole', () {
      final channel = catalogue.channels.first;

      expect(channel.id, 3554);
      expect(channel.slug, '3554-zradniki-hd');
      expect(channel.name, 'SWEET.TV Originals HD');
      expect(channel.colour, '#23D3DC');
      expect(channel.freeToWatch, isTrue);
      expect(channel.iconUrl, isNotNull);
      expect(channel.categories, contains(29));
    });

    test('carries what is on right now, without a second request', () {
      expect(
        catalogue.channels.first.nowPlaying,
        'Відкривай український край - Львів',
      );
      expect(sweet.asked, hasLength(1));
    });

    test('turns catchup into a number of days', () {
      expect(catalogue.channels.first.catchupDays, 7);
      expect(catalogue.channels.first.hasCatchup, isTrue);
    });

    test('sorts categories the way the site shows them', () {
      final orders = catalogue.categories.map((c) => c.order).toList();
      expect(orders, orderedEquals(List.of(orders)..sort()));
      expect(catalogue.categories.first.isAll, isTrue);
    });

    test('filters by category', () {
      final some = catalogue.inCategory(29);

      expect(some, isNotEmpty);
      expect(some.every((c) => c.categories.contains(29)), isTrue);
    });

    test('finds a channel by the id the stream API wants', () {
      expect(catalogue.byId(3554)?.name, 'SWEET.TV Originals HD');
      expect(catalogue.byId(1), isNull);
    });
  });

  group('the schedule', () {
    late SweetSchedule schedule;
    late FakeSweet sweet;

    setUp(() async {
      sweet = FakeSweet({
        '/tv/epg/v3/3554/21-08-2026/uk.json': fixture('epg-day.json'),
      });
      schedule = await SweetTvClient(
        send: sweet.call,
        device: _device,
      ).schedule(3554, day: DateTime(2026, 8, 21));
    });

    test('asks for the day, day-first rather than ISO', () {
      expect(sweet.asked.single.url.path, '/tv/epg/v3/3554/21-08-2026/uk.json');
    });

    test('reads a programme whole', () {
      final first = schedule.programmes.first;

      expect(first.title, 'Вгадай мелодію Серія 7');
      expect(first.start.isBefore(first.stop), isTrue);
      expect(first.length.inMinutes, greaterThan(0));
      expect(first.available, isTrue);
    });

    test('says what is on at a moment, and what follows', () {
      final first = schedule.programmes.first;
      final middle = first.start.add(first.length ~/ 2);

      expect(schedule.onAt(middle)?.title, first.title);
      expect(schedule.afterAt(middle)?.title, schedule.programmes[1].title);
    });

    test('how far through it is', () {
      final first = schedule.programmes.first;

      expect(first.progressAt(first.start), 0);
      expect(first.progressAt(first.stop), 1);
      expect(
        first.progressAt(first.start.add(first.length ~/ 2)),
        closeTo(0.5, 0.02),
      );
    });

    test('a moment outside the day has nothing on', () {
      expect(schedule.onAt(DateTime(2020)), isNull);
    });

    test('the next programme after the last one belongs to tomorrow', () {
      final last = schedule.programmes.last;

      expect(
        schedule.afterAt(last.start.add(const Duration(seconds: 1))),
        isNull,
        reason: 'stitching two days together would be a lie about one answer',
      );
    });

    test('between programmes, the next is the one about to start', () {
      final first = schedule.programmes.first;
      // The captured day has small gaps between programmes.
      final gap = first.stop.add(const Duration(seconds: 5));

      final next = schedule.afterAt(gap);
      expect(next, isNotNull);
      expect(next!.start.isAfter(gap), isTrue);
    });
  });

  group('opening a stream', () {
    Future<SweetStream> open({String? body}) {
      final sweet = FakeSweet({
        '/TvService/OpenStream.json': body ?? fixture('open-stream.json'),
      });
      return SweetTvClient(send: sweet.call, device: _device).openStream(3554);
    }

    test('sends the channel, the uuid and the scheme it can play', () async {
      final sweet = FakeSweet({
        '/TvService/OpenStream.json': fixture('open-stream.json'),
      });
      await SweetTvClient(send: sweet.call, device: _device).openStream(3554);

      final request = sweet.asked.single;
      final sent = jsonDecode(request.body!) as Map<String, dynamic>;

      expect(request.method, 'POST');
      expect(sent['channel_id'], 3554);
      expect(sent['uuid'], _device.uuid);
      expect(sent['accept_scheme'], ['HTTP_HLS']);
      expect(request.headers['x-device'], '1;22;39;2;9.0.24');
      expect(request.headers['x-device-id'], _device.uuid);
      expect(
        request.headers['referer'],
        'https://sweet.tv/',
        reason: 'the stream host refuses without one',
      );
    });

    test('hands back a lease, not an address', () async {
      final stream = await open();

      expect(stream.url, startsWith('https://'));
      expect(stream.streamId, 1796626390);
      expect(stream.refreshAfter, const Duration(minutes: 5));
      expect(
        stream.url,
        contains('fastad.pro'),
        reason: 'the stream goes through ad stitching, not sweet.tv',
      );
      expect(stream.directUrl, contains('sweet.tv'));
    });

    test('also builds the plain-http address out of the host block', () async {
      final stream = await open();

      expect(
        stream.plainUrl,
        'http://stitch-ua5.fastad.pro${_capturedPath}',
        reason: 'host, port and path are exactly what that block is for',
      );
    });

    test('no host block means no plain address to offer', () async {
      final stream = await open(
        body: '{"result":"OK","url":"https://x.test/a.m3u8","stream_id":1}',
      );

      expect(stream.plainUrl, isNull);
      expect(stream.url, 'https://x.test/a.m3u8');
    });

    test('a port other than 80 is kept', () async {
      final stream = await open(
        body:
            '{"result":"OK","url":"https://x.test/a.m3u8","stream_id":1,'
            '"http_stream":{"host":{"address":"h.test","port":8080},'
            '"url":"/a.m3u8?x=1"}}',
      );

      expect(stream.plainUrl, 'http://h.test:8080/a.m3u8?x=1');
    });

    test('a channel that is not free is refused readably', () {
      expect(
        () => open(body: '{"result":"NoAuth"}'),
        throwsA(
          isA<SweetTvException>().having(
            (e) => e.message,
            'message',
            contains('вільного'),
          ),
        ),
      );
    });

    test('an OK with no URL is still a failure', () {
      expect(
        () => open(body: '{"result":"OK"}'),
        throwsA(isA<SweetTvException>()),
      );
    });

    test('closing never throws, whatever the service says', () async {
      final sweet = FakeSweet({
        '/TvService/CloseStream.json': '{"result":"NoAuth"}',
      });

      await expectLater(
        SweetTvClient(send: sweet.call, device: _device).closeStream(1),
        completes,
      );
    });
  });

  group('when things go wrong', () {
    test('a refusing host is a message, not a stack trace', () {
      final sweet = FakeSweet({
        '/webapi/v2/public/ua-uk/free-tv/channel_list': '{}',
      })..status = 503;

      expect(
        () => SweetTvClient(send: sweet.call, device: _device).channels(),
        throwsA(
          isA<SweetTvException>().having((e) => e.statusCode, 'status', 503),
        ),
      );
    });

    test('a dead socket is wrapped, not leaked', () {
      final client = SweetTvClient(
        send: (_) => throw const SocketException('down'),
        device: _device,
      );

      expect(
        () => client.channels(),
        throwsA(
          isA<SweetTvException>()
              .having((e) => e.cause, 'cause', isA<SocketException>())
              .having((e) => e.url, 'url', isNotNull),
        ),
      );
    });

    test('a page of HTML where JSON was expected', () {
      final sweet = FakeSweet({
        '/webapi/v2/public/ua-uk/free-tv/channel_list': '<html>nope</html>',
      });

      expect(
        () => SweetTvClient(send: sweet.call, device: _device).channels(),
        throwsA(
          isA<SweetTvException>().having(
            (e) => e.message,
            'message',
            contains('JSON'),
          ),
        ),
      );
    });
  });

  test('another locale is a matter of one value', () {
    const site = SweetTvSite(locale: 'ua-en', language: 'en');

    expect(
      site.channelList().path,
      '/webapi/v2/public/ua-en/free-tv/channel_list',
    );
    expect(
      site.schedule(1, DateTime(2026, 1, 5)).path,
      '/tv/epg/v3/1/05-01-2026/en.json',
    );
  });
}
