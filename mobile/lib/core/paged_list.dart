/// One page of a list: its rows and how many rows the whole list has.
typedef ListPage = ({List<Map<String, dynamic>> rows, int total});

/// Fetches [page] (from 1) of a list, [limit] rows at a time.
typedef PageFetcher = Future<ListPage> Function(int page, int limit);

/// Reads a long list page by page, for screens that show more as the user
/// scrolls. The items screens used to ask for one page (200 items, or 60 in
/// the item picker) and never for the rest.
///
/// Call [reset] for a fresh list (first open, new search or filter) and
/// [more] near the end of the list. An answer that arrives after a newer
/// [reset] is dropped, so a slow page for an old search never mixes into the
/// new one; both then return false.
class PagedRows {
  PagedRows(this.fetch, {this.pageSize = 100});

  final PageFetcher fetch;
  final int pageSize;

  List<Map<String, dynamic>> rows = [];

  /// How many rows the server says the whole list has.
  int total = 0;

  int _page = 0;
  int _generation = 0;
  bool _ended = true;
  bool _loadingMore = false;

  /// True while a [more] call is fetching.
  bool get loadingMore => _loadingMore;

  /// True when rows are left to fetch.
  bool get hasMore => !_ended && rows.length < total;

  /// True when the last [more] failed. Screens then wait for a tap on Show
  /// more instead of trying again on every scroll.
  bool failed = false;

  /// Fetches the first page, replacing the rows. Returns false when a newer
  /// [reset] overtook it. Errors are passed on.
  Future<bool> reset() async {
    final mine = ++_generation;
    _loadingMore = false;
    failed = false;
    final page = await fetch(1, pageSize);
    if (mine != _generation) return false;
    rows = [...page.rows];
    total = page.total;
    _page = 1;
    _ended = page.rows.length < pageSize;
    return true;
  }

  /// Fetches the next page and adds it. Returns false when there was
  /// nothing to fetch, one was already on its way, or a [reset] overtook it.
  /// On an error the same page is asked for again next time.
  Future<bool> more() async {
    if (_loadingMore || !hasMore) return false;
    final mine = _generation;
    _loadingMore = true;
    try {
      final page = await fetch(_page + 1, pageSize);
      if (mine != _generation) return false;
      _page++;
      // A row added or removed while paging shifts the pages by one; keep
      // each row once.
      final have = {for (final r in rows) '${r['id']}'};
      rows = [
        ...rows,
        for (final r in page.rows)
          if (r['id'] == null || !have.contains('${r['id']}')) r,
      ];
      total = page.total;
      _ended = page.rows.length < pageSize;
      failed = false;
      return true;
    } catch (_) {
      if (mine == _generation) failed = true;
      rethrow;
    } finally {
      if (mine == _generation) _loadingMore = false;
    }
  }
}
