import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// How far a download has got.
class ApkProgress {
  const ApkProgress({required this.received, this.total});

  final int received;

  /// What the server said it was sending, when it said. A mirror that answers
  /// without `Content-Length` leaves this null, and the bar has to be
  /// indeterminate rather than wrong.
  final int? total;

  double? get fraction =>
      total == null || total! <= 0 ? null : (received / total!).clamp(0.0, 1.0);
}

/// Raised when an APK could not be fetched.
class DownloadException implements Exception {
  const DownloadException(this.message);

  final String message;

  @override
  String toString() => 'DownloadException: $message';
}

/// Pulls an APK down to a file on the box, reporting progress as it goes.
///
/// Streamed rather than read whole: some of these are 50 MB and more, and a box
/// with a gigabyte of RAM should not be holding one of them twice over — once
/// in a byte list and once on disk.
class ApkDownloader {
  ApkDownloader({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;

  void close() => _http.close();

  /// Fetches [url] into [directory] and returns the file.
  ///
  /// [onProgress] fires as bytes land. Passing a [cancelled] future that
  /// completes stops the download and deletes the part-file — a 50 MB download
  /// nobody is waiting for any more is a lot of somebody's bandwidth.
  Future<File> download(
    String url, {
    required String directory,
    required String fileName,
    void Function(ApkProgress)? onProgress,
    Future<void>? cancelled,
  }) async {
    final file = File('$directory/$fileName');
    // A part-file left behind by a download that failed halfway would otherwise
    // be appended to and produce a corrupt APK.
    final partial = File('${file.path}.part');
    if (partial.existsSync()) await partial.delete();

    http.StreamedResponse response;
    try {
      response = await _http
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      throw DownloadException('не вдалося почати завантаження: $error');
    }

    if (response.statusCode != 200) {
      throw DownloadException('сервер відповів ${response.statusCode}');
    }

    final total = response.contentLength;
    var received = 0;

    final sink = partial.openWrite();
    var stopped = false;
    final stop = cancelled?.then((_) => stopped = true);

    try {
      await for (final chunk in response.stream) {
        if (stopped) throw const DownloadException('скасовано');
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(ApkProgress(received: received, total: total));
      }
    } finally {
      await sink.close();
      unawaited(stop);
    }

    if (stopped) {
      await partial.delete();
      throw const DownloadException('скасовано');
    }

    // A truncated APK installs no better than no APK, and the installer's own
    // message for one is not something anybody can act on.
    if (total != null && received != total) {
      await partial.delete();
      throw const DownloadException('завантаження обірвалося');
    }

    if (file.existsSync()) await file.delete();
    return partial.rename(file.path);
  }
}
