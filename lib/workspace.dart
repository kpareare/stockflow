import 'package:sqflite/sqflite.dart';

class StockWorkspace {
  StockWorkspace._();
  static final instance = StockWorkspace._();

  // One shared workspace for every installation of the public StockFlow APK.
  static const String sharedOrganizationId = '00000000-0000-4000-8000-000000000001';
  String? organizationId = sharedOrganizationId;
  String businessName = 'StockFlow Bersama';
  String role = 'owner';
  bool get canManageTeam => true;
  bool get canManageFinances => true;
  bool get isOwner => false;

  Future<void> bindLocalDatabase(Database db) async {
    final rows = await db.query('app_meta', where: 'key = ?', whereArgs: ['workspace_id'], limit: 1);
    final previous = rows.isEmpty ? null : rows.first['value']?.toString();
    if (previous != null && previous != organizationId) {
      await db.transaction((txn) async {
        await txn.delete('movements');
        await txn.delete('expenses');
        await txn.delete('products');
      });
    }
    await db.insert('app_meta', {'key': 'workspace_id', 'value': organizationId!}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> load() async {
    organizationId = sharedOrganizationId;
    businessName = 'StockFlow Bersama';
    role = 'owner';
  }
}
