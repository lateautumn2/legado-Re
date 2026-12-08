import 'package:core_domain/core_domain.dart';

abstract interface class BookGroupRepository {
  Future<List<BookGroup>> listGroups();
  Future<void> upsertGroup(BookGroup group);
  Future<void> removeGroup(String id);
}

class InMemoryBookGroupRepository implements BookGroupRepository {
  InMemoryBookGroupRepository({List<BookGroup>? initialGroups})
      : _groups = List<BookGroup>.from(initialGroups ?? const <BookGroup>[]);

  final List<BookGroup> _groups;

  @override
  Future<List<BookGroup>> listGroups() async {
    final copy = List<BookGroup>.from(_groups)
      ..sort((a, b) => a.order.compareTo(b.order));
    return List<BookGroup>.unmodifiable(copy);
  }

  @override
  Future<void> upsertGroup(BookGroup group) async {
    final index = _groups.indexWhere((g) => g.id == group.id);
    if (index >= 0) {
      _groups[index] = group;
    } else {
      _groups.add(group);
    }
  }

  @override
  Future<void> removeGroup(String id) async {
    _groups.removeWhere((g) => g.id == id);
  }
}
