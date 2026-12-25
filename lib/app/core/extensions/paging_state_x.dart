import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

extension PagingStateX on PagingState {
  /// Whether the first page is here, be it without a single item. A list
  /// still waiting for it, or that failed to get it, has nothing true to say
  /// while it is fetched again.
  bool get hasFirstPage => switch (status) {
    PagingStatus.loadingFirstPage || PagingStatus.firstPageError => false,
    PagingStatus.noItemsFound ||
    PagingStatus.ongoing ||
    PagingStatus.subsequentPageError ||
    PagingStatus.completed => true,
  };
}
