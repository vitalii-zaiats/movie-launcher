/// Where a piece of async state currently stands.
///
/// Used inside the cubit states rather than modelling each phase as its own
/// state class: the catalog has to keep showing the items it already has while
/// the next page loads, which a one-state-per-phase hierarchy makes awkward.
enum LoadStatus {
  initial,
  loading,
  success,
  failure;

  bool get isInitial => this == LoadStatus.initial;
  bool get isLoading => this == LoadStatus.loading;
  bool get isSuccess => this == LoadStatus.success;
  bool get isFailure => this == LoadStatus.failure;
}
