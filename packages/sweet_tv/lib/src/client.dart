import 'dart:convert';

import 'device.dart';
import 'models.dart';
import 'transport.dart';

/// Raised when sweet.tv could not be read.
class SweetTvException implements Exception {
  const SweetTvException(this.message, {this.url, this.statusCode, this.cause});

  final String message;
  final Uri? url;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() =>
      'SweetTvException: $message${url == null ? '' : ' ($url)'}';
}

/// Where the three halves of this API live.
///
/// Three hosts, three jobs: the site serves the catalogue, `api` opens streams,
/// `static` holds the schedule. They want different headers, which is the only
/// reason this is a class and not a constant.
class SweetTvSite {
  const SweetTvSite({
    this.site = 'https://sweet.tv',
    this.api = 'https://api.sweet.tv',
    this.static = 'https://static.sweet.tv',
    this.locale = 'ua-uk',
    this.language = 'uk',
  });

  final String site;
  final String api;
  final String static;

  /// Country and language together, as the path spells it: `ua-uk`, `ua-en`,
  /// `ua-ru`.
  final String locale;

  /// Just the language, which is what the schedule files are named by.
  final String language;

  static const sweet = SweetTvSite();

  Uri channelList() =>
      Uri.parse('$site/webapi/v2/public/$locale/free-tv/channel_list');

  Uri channelPage(String slug) =>
      Uri.parse('$site/webapi/v2/public/$locale/free-tv/$slug');

  /// `…/tv/epg/v3/3554/21-08-2026/uk.json` — the date is day-first, not ISO.
  Uri schedule(int channelId, DateTime day) {
    final d = day.day.toString().padLeft(2, '0');
    final m = day.month.toString().padLeft(2, '0');
    return Uri.parse(
      '$static/tv/epg/v3/$channelId/$d-$m-${day.year}/$language.json',
    );
  }

  Uri openStream() => Uri.parse('$api/TvService/OpenStream.json');

  Uri closeStream() => Uri.parse('$api/TvService/CloseStream.json');
}

/// sweet.tv's free channels: what there is, what is on, and how to play it.
///
/// No account anywhere. What stands in for one is [SweetDevice] — a UUID the
/// caller invents and keeps. Channels that are not free will not open through
/// this, and the client says so rather than pretending.
class SweetTvClient {
  const SweetTvClient({
    required this.send,
    required this.device,
    this.site = SweetTvSite.sweet,
  });

  final SweetTvTransport send;
  final SweetDevice device;
  final SweetTvSite site;

  /// Every free channel, with its categories.
  Future<SweetCatalogue> channels() async {
    final json = await _get(
      site.channelList(),
      headers: const {'x-device': 'web'},
    );

    final categories = [
      for (final raw in json['categories'] as List? ?? const [])
        if (raw is Map<String, dynamic>) SweetCategory.fromJson(raw),
    ]..sort((a, b) => a.order.compareTo(b.order));

    return SweetCatalogue(
      channels: [
        for (final raw in json['channels'] as List? ?? const [])
          if (raw is Map<String, dynamic>) SweetChannel.fromJson(raw),
      ],
      categories: categories,
    );
  }

  /// One channel's programmes for one day. Defaults to today.
  ///
  /// A separate file per channel per day, so this is one small request rather
  /// than a slice of a large one — which is what makes it reasonable to ask
  /// for the channel somebody is looking at and no others.
  Future<SweetSchedule> schedule(int channelId, {DateTime? day}) async {
    final url = site.schedule(channelId, day ?? DateTime.now());
    final body = await _body(url);

    final decoded = _decode(body, url);
    if (decoded is! List) {
      throw SweetTvException('розклад прийшов не списком', url: url);
    }

    return SweetSchedule([
      for (final raw in decoded)
        if (raw is Map<String, dynamic>) SweetProgramme.fromJson(raw),
    ]);
  }

  /// Asks for a playable URL.
  ///
  /// What comes back is a lease: it carries a session, points at an
  /// ad-stitching host and goes stale after [SweetStream.refreshAfter]. Ask
  /// again rather than storing it.
  Future<SweetStream> openStream(int channelId) async {
    final url = site.openStream();
    final json = await _post(url, {
      'channel_id': channelId,
      'multistream': true,
      'uuid': device.uuid,
      'consent': null,
      'accept_scheme': ['HTTP_HLS'],
    });

    final result = json['result'] as String?;
    if (result != 'OK') {
      throw SweetTvException(switch (result) {
        'NoAuth' => 'канал не для вільного перегляду',
        null => 'сервіс відповів без результату',
        _ => 'сервіс відмовив: $result',
      }, url: url);
    }

    final stream = SweetStream.fromJson(json);
    if (stream.url.isEmpty) {
      throw SweetTvException('відповідь без адреси потоку', url: url);
    }
    return stream;
  }

  /// Tells the service the stream is done with.
  ///
  /// Best effort, and ignorable: without an account it answers `NoAuth` and the
  /// lease simply expires on its own. Failure here is never worth showing.
  Future<void> closeStream(int streamId) async {
    try {
      await _post(site.closeStream(), {'stream_id': streamId});
    } on SweetTvException {
      // Nothing downstream cares.
    }
  }

  Future<Map<String, dynamic>> _get(
    Uri url, {
    Map<String, String> headers = const {},
  }) async {
    final decoded = _decode(await _body(url, headers: headers), url);
    if (decoded is! Map<String, dynamic>) {
      throw SweetTvException('відповідь не є обʼєктом', url: url);
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _post(Uri url, Map<String, Object?> body) async {
    final response = await _send(
      SweetTvRequest(
        method: 'POST',
        url: url,
        headers: {
          'content-type': 'application/json',
          'x-accept-language': site.language,
          'x-device': device.header,
          'x-device-id': device.uuid,
          // The stream host checks it. Without one it answers, but with a
          // refusal rather than a stream.
          'referer': '${site.site}/',
        },
        body: jsonEncode(body),
      ),
    );

    final decoded = _decode(response, url);
    if (decoded is! Map<String, dynamic>) {
      throw SweetTvException('відповідь не є обʼєктом', url: url);
    }
    return decoded;
  }

  Future<String> _body(Uri url, {Map<String, String> headers = const {}}) =>
      _send(SweetTvRequest(method: 'GET', url: url, headers: headers));

  Future<String> _send(SweetTvRequest request) async {
    final SweetTvResponse response;
    try {
      response = await send(request);
    } on SweetTvException {
      rethrow;
    } catch (error) {
      throw SweetTvException(
        'не вдалося звернутися до sweet.tv',
        url: request.url,
        cause: error,
      );
    }

    if (!response.isSuccess) {
      throw SweetTvException(
        'сервіс відповів ${response.statusCode}',
        url: request.url,
        statusCode: response.statusCode,
      );
    }
    return response.body;
  }

  Object? _decode(String body, Uri url) {
    try {
      return jsonDecode(body);
    } on FormatException catch (error) {
      throw SweetTvException('відповідь не є JSON', url: url, cause: error);
    }
  }
}
