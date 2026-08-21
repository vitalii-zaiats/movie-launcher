/// One free channel.
class SweetChannel {
  const SweetChannel({
    required this.id,
    required this.slug,
    required this.name,
    this.iconUrl,
    this.bannerUrl,
    this.colour,
    this.categories = const [],
    this.freeToWatch = true,
    this.catchupDays = 0,
    this.nowPlaying,
  });

  /// What [SweetTvClient.openStream] wants. The slug is only ever a URL.
  final int id;

  final String slug;
  final String name;

  /// Served over plain **http**, not https — an Android box needs a cleartext
  /// exception or the scheme swapped before these load.
  final String? iconUrl;
  final String? bannerUrl;

  /// The channel's own accent, `#23D3DC`, as the catalogue writes it.
  final String? colour;

  /// Ids from the catalogue's category list. A channel belongs to several, and
  /// `1000` is the pseudo-category "all".
  final List<int> categories;

  /// Whether it opens without an account. Everything on the free list does; a
  /// channel that does not would need one, which this package cannot provide.
  final bool freeToWatch;

  /// How many days back the archive goes. `0` for live only.
  final int catchupDays;

  /// Title of whatever is on right now, as the list itself reports it.
  ///
  /// Worth having: it comes free with the list, so a whole grid can say what
  /// is on without one request per channel. It carries no times, which is what
  /// [SweetTvClient.schedule] is for.
  final String? nowPlaying;

  bool get hasCatchup => catchupDays > 0;

  static SweetChannel fromJson(Map<String, dynamic> json) => SweetChannel(
    id: (json['id'] as num).toInt(),
    slug: json['slug'] as String? ?? '',
    name: json['name'] as String? ?? json['title'] as String? ?? '',
    iconUrl: _url(json['icon_v2_url'] ?? json['icon_small_url']),
    bannerUrl: _url(json['banner_url']),
    colour: json['colour'] as String?,
    categories: [
      for (final id in json['category'] as List? ?? const [])
        if (id is num) id.toInt(),
    ],
    freeToWatch: json['available_without_auth'] as bool? ?? false,
    catchupDays: (json['catchup'] as bool? ?? false)
        ? (json['catchup_duration'] as num?)?.toInt() ?? 0
        : 0,
    nowPlaying: _text(json['epg_now']),
  );

  @override
  bool operator ==(Object other) => other is SweetChannel && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'SweetChannel($id, $name)';
}

/// A grouping the catalogue offers as a chip.
class SweetCategory {
  const SweetCategory({
    required this.id,
    required this.title,
    this.slug,
    this.order = 0,
  });

  final int id;
  final String title;

  /// Absent on the "all" pseudo-category, which is the only one without a page
  /// of its own.
  final String? slug;

  /// What the site sorts them by. Not the order they arrive in.
  final int order;

  /// The catch-all every channel belongs to.
  static const allId = 1000;

  bool get isAll => id == allId;

  static SweetCategory fromJson(Map<String, dynamic> json) => SweetCategory(
    id: (json['id'] as num).toInt(),
    title: json['title'] as String? ?? json['caption'] as String? ?? '',
    slug: json['slug'] as String?,
    order: (json['order'] as num?)?.toInt() ?? 0,
  );

  @override
  String toString() => 'SweetCategory($id, $title)';
}

/// The whole free list, in one answer.
class SweetCatalogue {
  const SweetCatalogue({required this.channels, required this.categories});

  final List<SweetChannel> channels;

  /// In the order the site shows them, which is not the order they arrive in.
  final List<SweetCategory> categories;

  List<SweetChannel> inCategory(int id) => [
    for (final channel in channels)
      if (channel.categories.contains(id)) channel,
  ];

  SweetChannel? byId(int id) {
    for (final channel in channels) {
      if (channel.id == id) return channel;
    }
    return null;
  }
}

/// One programme in a channel's day.
class SweetProgramme {
  const SweetProgramme({
    required this.id,
    required this.title,
    required this.start,
    required this.stop,
    this.available = true,
  });

  final int id;
  final String title;

  /// Local time. The API sends unix seconds and says nothing about a zone; the
  /// schedule is Ukrainian and so, on one of these boxes, is the clock.
  final DateTime start;
  final DateTime stop;

  /// Whether the archive holds it. False for programmes rights do not cover.
  final bool available;

  Duration get length => stop.difference(start);

  bool isOnAt(DateTime moment) =>
      !moment.isBefore(start) && moment.isBefore(stop);

  /// 0–1 through this programme, clamped. Where the bar under "зараз" comes
  /// from.
  double progressAt(DateTime moment) {
    final total = length.inSeconds;
    if (total <= 0) return 0;
    final done = moment.difference(start).inSeconds / total;
    return done < 0 ? 0 : (done > 1 ? 1 : done);
  }

  static SweetProgramme fromJson(Map<String, dynamic> json) => SweetProgramme(
    id: (json['id'] as num?)?.toInt() ?? 0,
    title: _text(json['text']) ?? '',
    start: _time(json['time_start']),
    stop: _time(json['time_stop']),
    available: json['available'] as bool? ?? true,
  );

  @override
  String toString() => 'SweetProgramme($title)';
}

/// A channel's programmes for one day, in order.
class SweetSchedule {
  const SweetSchedule(this.programmes);

  final List<SweetProgramme> programmes;

  bool get isEmpty => programmes.isEmpty;

  /// What is on at [moment], or `null` outside the day this covers.
  SweetProgramme? onAt(DateTime moment) {
    for (final programme in programmes) {
      if (programme.isOnAt(moment)) return programme;
    }
    return null;
  }

  /// What follows it. `null` when [moment] is inside the last programme of the
  /// day — the next one belongs to tomorrow's answer, and this package does
  /// not stitch two days together behind the caller's back.
  SweetProgramme? afterAt(DateTime moment) {
    for (var i = 0; i < programmes.length; i++) {
      if (programmes[i].isOnAt(moment)) {
        return i + 1 < programmes.length ? programmes[i + 1] : null;
      }
    }
    // Between programmes, or before the first: the next one to start.
    for (final programme in programmes) {
      if (programme.start.isAfter(moment)) return programme;
    }
    return null;
  }
}

/// A lease on a channel's stream.
class SweetStream {
  const SweetStream({
    required this.url,
    required this.streamId,
    required this.refreshAfter,
    this.plainUrl,
    this.directUrl,
  });

  /// HLS master playlist: 480p, 720p and 1080p in the traffic captured.
  ///
  /// Points at an ad-stitching host rather than at sweet.tv, and carries a
  /// session in its query — it is a lease, not an address. Store the channel
  /// id and ask again; do not store this.
  final String url;

  /// The same stream over plain http, built from the `http_stream` block the
  /// answer also carries — host, port and path, which is what that block is
  /// for.
  ///
  /// Not a fallback to reach for lightly, but on Android it is the one that
  /// works. The stitching host presents a chain ending in the old *Go Daddy
  /// Class 2* root, signed with SHA-1, and Android rejects the whole chain over
  /// it — `Signature uses an insecure hash function` — even though a modern
  /// root is already in it. Desktop clients accept the same chain, which is why
  /// this only shows up on a box. The scheme carries through the playlist: ask
  /// over http and the variants and segments come back http too.
  final String? plainUrl;

  /// What [SweetTvClient.closeStream] takes.
  final int streamId;

  /// How long before the lease should be renewed. Five minutes in every
  /// answer seen.
  final Duration refreshAfter;

  /// The same stream without the ad stitching, offered for casting. Present in
  /// every captured answer, undocumented, and not something to rely on.
  final String? directUrl;

  static SweetStream fromJson(Map<String, dynamic> json) => SweetStream(
    url: json['url'] as String? ?? '',
    plainUrl: _plain(json['http_stream']),
    streamId: (json['stream_id'] as num?)?.toInt() ?? 0,
    refreshAfter: Duration(
      seconds: (json['update_interval'] as num?)?.toInt() ?? 300,
    ),
    directUrl: json['chrome_cast_url'] as String?,
  );

  /// `http://host[:port]/path?query` out of the `http_stream` block.
  static String? _plain(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;

    final host = raw['host'];
    final path = raw['url'] as String?;
    if (host is! Map<String, dynamic> || path == null || path.isEmpty) {
      return null;
    }

    final address = host['address'] as String?;
    if (address == null || address.isEmpty) return null;

    final port = (host['port'] as num?)?.toInt() ?? 80;
    return 'http://$address${port == 80 ? '' : ':$port'}$path';
  }

  @override
  String toString() => 'SweetStream($streamId)';
}

DateTime _time(Object? seconds) => DateTime.fromMillisecondsSinceEpoch(
  ((seconds as num?)?.toInt() ?? 0) * 1000,
);

String? _url(Object? raw) {
  final url = raw as String?;
  return url == null || url.isEmpty ? null : url;
}

String? _text(Object? raw) {
  final text = raw as String?;
  return text == null || text.trim().isEmpty ? null : text.trim();
}
