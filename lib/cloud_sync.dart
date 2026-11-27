import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite/sqflite.dart';
import 'workspace.dart';

class StockCloudSync {
  StockCloudSync._();
  static final instance = StockCloudSync._();

  SupabaseClient get client => Supabase.instance.client;

  Future<void> sync(Database db) async {
    await StockWorkspace.instance.load();
    await StockWorkspace.instance.bindLocalDatabase(db);
    await _pushProducts(db);
    await _pushMovements(db);
    await _pushExpenses(db);
    await _pullProducts(db);
    await _pullMovements(db);
    await _pullExpenses(db);
  }

  Future<void> _pushProducts(Database db) async {
    final rows = await db.query('products', where: 'sync_dirty = 1');
    for (final row in rows) {
      final data = {
        'organization_id': StockWorkspace.instance.organizationId,
        'name': row['name'],
        'sku': row['sku'] ?? '',
        'category': row['category'] ?? '',
        'cost': row['cost'] ?? 0,
        'price': row['price'] ?? 0,
        'min_stock': row['min_stock'] ?? 0,
        'stock': row['stock'] ?? 0,
        'is_archived': (row['is_archived'] as int? ?? 0) == 1,
      };
      final cloudId = row['cloud_id'] as int?;
      if (cloudId == null) {
        final created = await client.from('products').insert(data).select('id').single();
        await db.update('products', {'cloud_id': created['id'], 'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
      } else {
        final updated = await client.from('products').update(data).eq('id', cloudId).select('id');
        if (updated.isEmpty) {
          final created = await client.from('products').insert(data).select('id').single();
          await db.update('products', {'cloud_id': created['id'], 'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
        } else {
          await db.update('products', {'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
        }
      }
    }
  }

  Future<void> _pushMovements(Database db) async {
    final rows = await db.query('movements', where: 'sync_dirty = 1');
    for (final row in rows) {
      final products = await db.query('products', columns: ['cloud_id'], where: 'id = ?', whereArgs: [row['product_id']], limit: 1);
      if (products.isEmpty || products.first['cloud_id'] == null) continue;
      final data = {
        'organization_id': StockWorkspace.instance.organizationId,
        'product_id': products.first['cloud_id'],
        'product_name': row['product_name'],
        'type': row['type'],
        'qty': row['qty'],
        'unit_cost': row['unit_cost'],
        'unit_price': row['unit_price'],
        'total': row['total'],
        'profit': row['profit'],
        'actual_received': row['actual_received'] ?? row['total'],
        'supplier': row['supplier'] ?? '',
        'payment': row['payment'] ?? '',
        'note': row['note'] ?? '',
        'is_void': (row['is_void'] as int? ?? 0) == 1,
        'created_at': row['created_at'],
      };
      final cloudId = row['cloud_id'] as int?;
      if (cloudId == null) {
        final created = await client.from('movements').insert(data).select('id').single();
        await db.update('movements', {'cloud_id': created['id'], 'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
      } else {
        final updated = await client.from('movements').update(data).eq('id', cloudId).select('id');
        if (updated.isEmpty) {
          final created = await client.from('movements').insert(data).select('id').single();
          await db.update('movements', {'cloud_id': created['id'], 'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
        } else {
          await db.update('movements', {'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
        }
      }
    }
  }

  Future<void> _pushExpenses(Database db) async {
    final rows = await db.query('expenses', where: 'sync_dirty = 1');
    for (final row in rows) {
      final data = {
        'organization_id': StockWorkspace.instance.organizationId,
        'title': row['title'],
        'amount': row['amount'],
        'created_at': row['created_at'],
      };
      final cloudId = row['cloud_id'] as int?;
      if (cloudId == null) {
        final created = await client.from('expenses').insert(data).select('id').single();
        await db.update('expenses', {'cloud_id': created['id'], 'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
      } else {
        final updated = await client.from('expenses').update(data).eq('id', cloudId).select('id');
        if (updated.isEmpty) {
          final created = await client.from('expenses').insert(data).select('id').single();
          await db.update('expenses', {'cloud_id': created['id'], 'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
        } else {
          await db.update('expenses', {'sync_dirty': 0}, where: 'id = ?', whereArgs: [row['id']]);
        }
      }
    }
  }

  Future<void> _pullProducts(Database db) async {
    final rows = await client.from('products').select().eq('organization_id', StockWorkspace.instance.organizationId!).order('id');
    for (final row in rows) {
      final cloudId = row['id'] as int;
      final local = await db.query('products', where: 'cloud_id = ?', whereArgs: [cloudId], limit: 1);
      final values = {
        'cloud_id': cloudId,
        'name': row['name'],
        'sku': row['sku'] ?? '',
        'category': row['category'] ?? '',
        'cost': row['cost'] ?? 0,
        'price': row['price'] ?? 0,
        'min_stock': row['min_stock'] ?? 0,
        'stock': row['stock'] ?? 0,
        'is_archived': row['is_archived'] == true ? 1 : 0,
        'created_at': row['created_at'] ?? DateTime.now().toIso8601String(),
        'sync_dirty': 0,
      };
      if (local.isEmpty) {
        await db.insert('products', values);
      } else {
        await db.update('products', values, where: 'cloud_id = ?', whereArgs: [cloudId]);
      }
    }
  }

  Future<void> _pullMovements(Database db) async {
    final rows = await client.from('movements').select().eq('organization_id', StockWorkspace.instance.organizationId!).order('id');
    for (final row in rows) {
      final productRows = await db.query('products', columns: ['id'], where: 'cloud_id = ?', whereArgs: [row['product_id']], limit: 1);
      if (productRows.isEmpty) continue;
      final cloudId = row['id'] as int;
      final local = await db.query('movements', where: 'cloud_id = ?', whereArgs: [cloudId], limit: 1);
      final values = {
        'cloud_id': cloudId,
        'product_id': productRows.first['id'],
        'product_name': row['product_name'],
        'type': row['type'],
        'qty': row['qty'],
        'unit_cost': row['unit_cost'],
        'unit_price': row['unit_price'],
        'total': row['total'],
        'profit': row['profit'],
        'actual_received': row['actual_received'] ?? row['total'],
        'supplier': row['supplier'] ?? '',
        'payment': row['payment'] ?? '',
        'note': row['note'] ?? '',
        'is_void': row['is_void'] == true ? 1 : 0,
        'created_at': row['created_at'],
        'sync_dirty': 0,
      };
      if (local.isEmpty) {
        await db.insert('movements', values);
      } else {
        await db.update('movements', values, where: 'cloud_id = ?', whereArgs: [cloudId]);
      }
    }
  }

  Future<void> _pullExpenses(Database db) async {
    final rows = await client.from('expenses').select().eq('organization_id', StockWorkspace.instance.organizationId!).order('id');
    for (final row in rows) {
      final cloudId = row['id'] as int;
      final local = await db.query('expenses', where: 'cloud_id = ?', whereArgs: [cloudId], limit: 1);
      final values = {
        'cloud_id': cloudId,
        'title': row['title'],
        'amount': row['amount'],
        'created_at': row['created_at'],
        'sync_dirty': 0,
      };
      if (local.isEmpty) {
        await db.insert('expenses', values);
      } else {
        await db.update('expenses', values, where: 'cloud_id = ?', whereArgs: [cloudId]);
      }
    }
  }
}
