import 'package:flutter/foundation.dart';

import '../../../core/widgets/semantic_badge.dart';
import '../../../data/models/product_mode.dart';
import '../../../data/models/scan_analysis_result.dart';
import '../../../data/services/pipeline_interfaces.dart';

/// Filter chips shown on the History screen.
enum HistoryFilter {
  all(label: 'All'),
  food(label: 'Food'),
  cosmetics(label: 'Cosmetics'),
  safe(label: 'Safe'),
  moderate(label: 'Moderate'),
  avoid(label: 'Avoid');

  const HistoryFilter({required this.label});
  final String label;
}

/// Manages loading, searching, filtering, deleting (with Undo), and clearing
/// local SQLite scan history.
class HistoryProvider extends ChangeNotifier {
  HistoryProvider(this._repository);

  final LocalHistoryRepository _repository;

  List<ScanAnalysisResult> _allScans = const [];
  HistoryFilter _activeFilter = HistoryFilter.all;
  String _searchQuery = '';
  bool _isLoading = false;

  List<ScanAnalysisResult> get allScans => _allScans;
  HistoryFilter get activeFilter => _activeFilter;
  String get searchQuery => _searchQuery;
  bool get isLoading => _isLoading;

  List<ScanAnalysisResult> get filteredScans {
    final query = _searchQuery.trim().toLowerCase();

    return _allScans.where((scan) {
      final matchesFilter = switch (_activeFilter) {
        HistoryFilter.all => true,
        HistoryFilter.food => scan.mode == ProductMode.food,
        HistoryFilter.cosmetics => scan.mode == ProductMode.cosmetic,
        HistoryFilter.safe => scan.verdict == SafetyLevel.safe,
        HistoryFilter.moderate => scan.verdict == SafetyLevel.caution,
        HistoryFilter.avoid => scan.verdict == SafetyLevel.avoid,
      };
      if (!matchesFilter) return false;

      if (query.isEmpty) return true;

      final inName = (scan.productName ?? '').toLowerCase().contains(query);
      final inCategory = scan.categoryLabel.toLowerCase().contains(query);
      final inMode = scan.mode.label.toLowerCase().contains(query);
      final inIngredients = scan.allIngredients.any(
        (i) => i.displayName.toLowerCase().contains(query),
      );
      return inName || inCategory || inMode || inIngredients;
    }).toList(growable: false);
  }

  Future<void> loadScans() async {
    _isLoading = true;
    notifyListeners();

    try {
      _allScans = await _repository.fetchAllScans();
    } catch (e) {
      debugPrint('PureCheck history load error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setFilter(HistoryFilter filter) {
    if (_activeFilter == filter) return;
    _activeFilter = filter;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  void resetFilters() {
    _activeFilter = HistoryFilter.all;
    _searchQuery = '';
    notifyListeners();
  }

  /// Removes [scan] locally and returns its previous index so Undo can restore it.
  Future<int> deleteScan(ScanAnalysisResult scan) async {
    final index = _allScans.indexWhere((s) => s.id == scan.id && s.timestamp == scan.timestamp);
    _allScans = List<ScanAnalysisResult>.from(_allScans)
      ..removeWhere((s) => s.id == scan.id && s.timestamp == scan.timestamp);
    notifyListeners();

    if (scan.id != null) {
      await _repository.deleteScan(scan.id!);
    }
    return index;
  }

  /// Restores a previously deleted scan (triggered from the Undo snackbar).
  Future<void> restoreScan(ScanAnalysisResult scan, {int? preferredIndex}) async {
    final newId = await _repository.saveScan(scan);
    final restored = scan.copyWith(id: newId);
    final nextList = List<ScanAnalysisResult>.from(_allScans);
    if (preferredIndex != null &&
        preferredIndex >= 0 &&
        preferredIndex <= nextList.length) {
      nextList.insert(preferredIndex, restored);
    } else {
      nextList.insert(0, restored);
    }
    _allScans = nextList;
    notifyListeners();
  }

  Future<void> clearAll() async {
    _allScans = const [];
    notifyListeners();
    await _repository.clearAllScans();
  }
}
