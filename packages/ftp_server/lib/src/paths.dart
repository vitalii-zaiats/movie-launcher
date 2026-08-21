import 'dart:io';

/// Turns what a client asks for into a path inside the shared directory.
///
/// The whole security of this server is here. A client can send anything —
/// `../../etc`, an absolute path, a symlink pointing out of the tree — and
/// every one of those has to end up either inside [root] or refused. Nothing
/// else in the server is allowed to build a path itself.
class FtpPaths {
  FtpPaths(Directory root) : root = _canonical(root);

  /// Resolved once, with symlinks followed: comparing against an unresolved
  /// root would let a link inside it point anywhere.
  final Directory root;

  /// Where the client thinks it is, as an FTP path: `/`, `/Movies`.
  String cwd = '/';

  /// Resolves [argument] against the current directory.
  ///
  /// Returns `null` when it would leave the shared directory, which the caller
  /// must answer with a refusal rather than a guess.
  String? resolve(String argument) {
    final wanted = argument.startsWith('/')
        ? argument
        : '${cwd == '/' ? '' : cwd}/$argument';

    final parts = <String>[];
    for (final part in wanted.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        // Climbing past the root stays at the root rather than escaping, which
        // is what a real server does and what clients expect.
        if (parts.isNotEmpty) parts.removeLast();
        continue;
      }
      parts.add(part);
    }

    final full = parts.isEmpty ? root.path : '${root.path}/${parts.join('/')}';

    // Belt and braces: the loop above cannot produce an escape, but a symlink
    // inside the tree can point outside it, and that only shows up once the
    // real path is asked for.
    final resolved = _resolveExisting(full);
    if (resolved != null && !_inside(resolved)) return null;

    return full;
  }

  /// The FTP-side path for [argument], for answering `PWD` after a `CWD`.
  String virtual(String argument) {
    final wanted = argument.startsWith('/')
        ? argument
        : '${cwd == '/' ? '' : cwd}/$argument';

    final parts = <String>[];
    for (final part in wanted.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
        continue;
      }
      parts.add(part);
    }
    return parts.isEmpty ? '/' : '/${parts.join('/')}';
  }

  bool _inside(String path) =>
      path == root.path || path.startsWith('${root.path}/');

  /// The real path of whatever exists at [path], or `null` when nothing does.
  static String? _resolveExisting(String path) {
    try {
      if (FileSystemEntity.typeSync(path) == FileSystemEntityType.notFound) {
        return null;
      }
      return File(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return null;
    }
  }

  static Directory _canonical(Directory directory) {
    try {
      return Directory(directory.resolveSymbolicLinksSync());
    } on FileSystemException {
      return directory;
    }
  }
}
