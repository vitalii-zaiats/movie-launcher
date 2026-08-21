/// The sections along the top, in the order they appear.
///
/// Named rather than indexed: the row was a list of strings and a `switch` on
/// position, and inserting one in the middle silently sent every tab after it
/// to the wrong screen. Storing which are *hidden* rather than which are shown
/// means a section added in a later version turns up for everybody.
enum NavTab {
  search('search', 'Пошук', optional: false),
  home('home', 'Головна', optional: false),
  catalog('catalog', 'Каталог'),
  tv('tv', 'ТБ'),
  playlists('playlists', 'Плейлисти'),
  fun('fun', 'Розваги'),
  cameras('cameras', 'Камери'),
  apps('apps', 'Застосунки'),
  storage('storage', 'Сховище');

  const NavTab(this.id, this.title, {this.optional = true});

  final String id;
  final String title;

  /// Whether it can be switched off.
  ///
  /// Home and search cannot: one is where BACK lands from everywhere, and the
  /// other is the only way to reach a title whose row was switched off. A box
  /// with neither would have no way out of itself.
  final bool optional;

  static NavTab? tryParse(String? id) {
    for (final tab in values) {
      if (tab.id == id) return tab;
    }
    return null;
  }
}
