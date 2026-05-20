import 'package:drift/drift.dart';

import '../database.dart';

class FilterRuleDao {
  final AppDatabase _db;

  FilterRuleDao(this._db);

  Future<List<FilterRuleRow>> getAllRules() =>
      _db.select(_db.filterRules).get();

  Future<void> insertRule(FilterRulesCompanion entry) =>
      _db.into(_db.filterRules).insert(entry);

  Future<void> deleteRule(String ruleId) =>
      (_db.delete(_db.filterRules)..where((t) => t.ruleId.equals(ruleId))).go();

  Future<void> updateEnabled(String ruleId, bool enabled) =>
      (_db.update(_db.filterRules)..where((t) => t.ruleId.equals(ruleId)))
          .write(FilterRulesCompanion(enabled: Value(enabled)));

  Stream<List<FilterRuleRow>> watchAllRules() =>
      _db.select(_db.filterRules).watch();
}
