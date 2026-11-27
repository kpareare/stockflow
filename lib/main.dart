import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'cloud_sync.dart';
import 'workspace.dart';
import 'inventory_rules.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  await Supabase.initialize(
    url: 'https://synlylkwzndjhhkuvpye.supabase.co',
    anonKey: 'sb_publishable_mu-MRgeFUPegacrZoOTRug_5dMa2PYC',
  );
  await StockDb.instance.database;
  RemoteTheme.start();
  runApp(const StockFlowApp());
}

final money = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);
final dateFmt = DateFormat('dd MMM yyyy', 'id_ID');

class RemoteTheme {
  static final ValueNotifier<Map<String, dynamic>> config =
      ValueNotifier<Map<String, dynamic>>({
    'name': 'Anime Sakura',
    'seed': '#EC78A8',
    'background': '#FFF4F8',
    'surface': '#FFFFFF',
    'input': '#FCE8F0',
    'brightness': 'light',
  });
  static Timer? _timer;
  static const String _configUrl =
      'https://raw.githubusercontent.com/aliefridho-netizen/stockflow-android/main/assets/theme.json';

  static Color color(String key, Color fallback) {
    final value = config.value[key]?.toString().replaceFirst('#', '');
    if (value == null || !RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(value)) {
      return fallback;
    }
    return Color(int.parse('FF$value', radix: 16));
  }

  static Future<void> load() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(_configUrl));
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) return;
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> &&
          decoded['seed'] is String &&
          decoded['background'] is String &&
          decoded['surface'] is String &&
          decoded['input'] is String) {
        config.value = decoded;
      }
    } catch (_) {
      // Keep the last known theme if the remote configuration is unavailable.
    } finally {
      client.close(force: true);
    }
  }

  static void start() {
    load();
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => load());
  }
}

class StockFlowApp extends StatelessWidget {
  const StockFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>>(
      valueListenable: RemoteTheme.config,
      builder: (context, themeConfig, _) {
        final seed = RemoteTheme.color('seed', const Color(0xFFEC78A8));
        final background = RemoteTheme.color('background', const Color(0xFFFFF4F8));
        final surface = RemoteTheme.color('surface', Colors.white);
        final input = RemoteTheme.color('input', const Color(0xFFFCE8F0));
        final brightness = themeConfig['brightness'] == 'dark'
            ? Brightness.dark : Brightness.light;
        return MaterialApp(
          title: 'StockFlow',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            brightness: brightness,
            colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: brightness),
            scaffoldBackgroundColor: background,
            appBarTheme: AppBarTheme(backgroundColor: background, elevation: 0),
            cardTheme: CardThemeData(
              color: surface.withValues(alpha: 0.88),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: input,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          home: const HomePage(),
        );
      },
    );
  }
}

class StockDb {
  StockDb._();
  static final instance = StockDb._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final root = await getDatabasesPath();
    _db = await openDatabase(
      p.join(root, 'stockflow.db'),
      version: 9,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            sku TEXT NOT NULL DEFAULT '',
            category TEXT NOT NULL DEFAULT '',
            cost INTEGER NOT NULL DEFAULT 0,
            price INTEGER NOT NULL DEFAULT 0,
            min_stock INTEGER NOT NULL DEFAULT 0,
            stock INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            cloud_id INTEGER,
            sync_dirty INTEGER NOT NULL DEFAULT 1,
            is_archived INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE movements(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            product_id INTEGER NOT NULL,
            product_name TEXT NOT NULL,
            type TEXT NOT NULL,
            qty INTEGER NOT NULL,
            unit_cost INTEGER NOT NULL,
            unit_price INTEGER NOT NULL,
            total INTEGER NOT NULL,
            profit INTEGER NOT NULL,
            actual_received INTEGER NOT NULL DEFAULT 0,
            supplier TEXT NOT NULL DEFAULT '',
            payment TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            is_void INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            cloud_id INTEGER,
            sync_dirty INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE app_meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)
        ''');
        await db.execute('''
          CREATE TABLE expenses(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            amount INTEGER NOT NULL,
            created_at TEXT NOT NULL,
            cloud_id INTEGER,
            sync_dirty INTEGER NOT NULL DEFAULT 1
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE movements ADD COLUMN is_void INTEGER NOT NULL DEFAULT 0');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE products ADD COLUMN cloud_id INTEGER');
          await db.execute('ALTER TABLE movements ADD COLUMN cloud_id INTEGER');
          await db.execute('ALTER TABLE expenses ADD COLUMN cloud_id INTEGER');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE products ADD COLUMN sync_dirty INTEGER NOT NULL DEFAULT 1');
          await db.execute('ALTER TABLE movements ADD COLUMN sync_dirty INTEGER NOT NULL DEFAULT 1');
          await db.execute('ALTER TABLE expenses ADD COLUMN sync_dirty INTEGER NOT NULL DEFAULT 1');
        }
        if (oldVersion < 5) {
          await db.execute('CREATE TABLE app_meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
        }
        if (oldVersion < 6) {
          await db.execute('ALTER TABLE products ADD COLUMN is_archived INTEGER NOT NULL DEFAULT 0');
        }
        // Pastikan kolom tersedia meskipun perangkat pernah memakai build
        // dengan nomor versi 7 yang belum membawa migrasi actual_received.
        final movementColumns = await db.rawQuery('PRAGMA table_info(movements)');
        final hasActualReceived = movementColumns.any(
          (column) => column['name'] == 'actual_received',
        );
        if (!hasActualReceived) {
          await db.execute(
            'ALTER TABLE movements ADD COLUMN actual_received INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            "UPDATE movements SET actual_received = total WHERE type = 'OUT'",
          );
        }
      },
    );
    return _db!;
  }

  Future<List<Map<String, Object?>>> products() async =>
      (await database).query('products', where: 'is_archived = 0', orderBy: 'name COLLATE NOCASE');
  Future<List<Map<String, Object?>>> movements() async =>
      (await database).query('movements', orderBy: 'id DESC');
  Future<List<Map<String, Object?>>> expenses() async =>
      (await database).query('expenses', orderBy: 'id DESC');

  Future<void> addProduct({
    required String name, required String sku, required String category,
    required int cost, required int price, required int minStock,
  }) async {
    await (await database).insert('products', {
      'name': name, 'sku': sku, 'category': category, 'cost': cost,
      'price': price, 'min_stock': minStock, 'stock': 0,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> saveMovement({
    required int productId, required String productName, required String type,
    required int qty, required int unitCost, required int unitPrice,
    required String supplier, required String payment, required String note,
    int? actualReceived,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('products', where: 'id = ?', whereArgs: [productId], limit: 1);
      if (rows.isEmpty) throw Exception('Produk tidak ditemukan');
      final current = (rows.first['stock'] as int?) ?? 0;
      final next = type == 'IN' ? current + qty : current - qty;
      if (next < 0) throw Exception('Stok tidak mencukupi. Stok tersedia: $current');
      if (qty <= 0 || (type != 'IN' && type != 'OUT') || unitCost < 0 || unitPrice < 0 || (actualReceived ?? 0) < 0) {
        throw Exception('Data transaksi tidak valid.');
      }
      final total = qty * (type == 'IN' ? unitCost : unitPrice);
      final profit = type == 'OUT'
          ? StockRules.saleProfit(quantity: qty, unitPrice: unitPrice, unitCost: unitCost)
          : 0;
      final previousCost = (rows.first['cost'] as int?) ?? 0;
      final weightedCost = type == 'IN'
          ? StockRules.weightedAverageCost(
              currentQty: current,
              currentAverageCost: previousCost,
              incomingQty: qty,
              incomingUnitCost: unitCost,
            )
          : previousCost;
      await txn.update('products', {'stock': next, 'sync_dirty': 1, if (type == 'IN') 'cost': weightedCost},
          where: 'id = ?', whereArgs: [productId]);
      await txn.insert('movements', {
        'product_id': productId, 'product_name': productName, 'type': type,
        'qty': qty, 'unit_cost': unitCost, 'unit_price': unitPrice,
        'total': total, 'profit': profit, 'actual_received': type == 'OUT' ? (actualReceived ?? total) : 0, 'supplier': supplier,
        'payment': payment, 'note': note, 'created_at': DateTime.now().toIso8601String(), 'sync_dirty': 1,
      });
    });
  }

  Future<void> cancelMovement(int movementId) async {
    final db = await database;
    await db.transaction((txn) async {
      final found = await txn.query('movements', where: 'id = ?', whereArgs: [movementId], limit: 1);
      if (found.isEmpty) throw Exception('Transaksi tidak ditemukan.');
      final movement = found.first;
      if ((movement['is_void'] as int? ?? 0) == 1) throw Exception('Transaksi sudah dibatalkan.');
      final productId = movement['product_id'] as int;
      final productRows = await txn.query('products', where: 'id = ?', whereArgs: [productId], limit: 1);
      if (productRows.isEmpty) throw Exception('Produk terkait tidak ditemukan.');
      final qty = movement['qty'] as int;
      final current = productRows.first['stock'] as int;
      final type = movement['type'];
      if (type != 'IN' && type != 'OUT') throw Exception('Jenis transaksi tidak valid.');
      final isIncoming = type == 'IN';
      if (isIncoming) {
        final laterSales = await txn.query(
          'movements',
          columns: ['id'],
          where: 'product_id = ? AND type = ? AND id > ? AND is_void = 0',
          whereArgs: [productId, 'OUT', movementId],
          limit: 1,
        );
        StockRules.ensureIncomingCancellationAllowed(
          currentStock: current,
          incomingQty: qty,
          hasLaterActiveSale: laterSales.isNotEmpty,
        );
      }
      final next = isIncoming ? current - qty : current + qty;
      await txn.update('products', {'stock': next, 'sync_dirty': 1}, where: 'id = ?', whereArgs: [productId]);
      await txn.update('movements', {'is_void': 1, 'sync_dirty': 1}, where: 'id = ?', whereArgs: [movementId]);
      final totals = await txn.rawQuery('''
        SELECT
          COALESCE(SUM(CASE WHEN type = 'IN' THEN qty * unit_cost ELSE 0 END), 0) AS bought,
          COALESCE(SUM(CASE WHEN type = 'OUT' THEN qty * unit_cost ELSE 0 END), 0) AS sold
        FROM movements WHERE product_id = ? AND is_void = 0
      ''', [productId]);
      if (next > 0) {
        final bought = (totals.first['bought'] as int?) ?? 0;
        final sold = (totals.first['sold'] as int?) ?? 0;
        final inventoryValue = bought - sold;
        if (inventoryValue < 0) {
          throw Exception('Nilai modal persediaan menjadi tidak valid. Transaksi terkait harus diperiksa terlebih dahulu.');
        }
        final recalculatedCost = StockRules.averageCostFromInventoryValue(
          inventoryValue: inventoryValue,
          stockQty: next,
        );
        await txn.update('products', {'cost': recalculatedCost, 'sync_dirty': 1}, where: 'id = ?', whereArgs: [productId]);
      }
    });
  }

  Future<void> updateProduct(int id, Map<String, Object?> values) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('products', columns: ['stock', 'cost'], where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) throw Exception('Produk tidak ditemukan.');
      final currentStock = (rows.first['stock'] as int?) ?? 0;
      final currentCost = (rows.first['cost'] as int?) ?? 0;
      final requestedCost = values['cost'];
      if (requestedCost is int) {
        StockRules.ensureCostEditAllowed(
          currentStock: currentStock,
          currentCost: currentCost,
          newCost: requestedCost,
        );
      }
      await txn.update('products', {...values, 'sync_dirty': 1}, where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> deleteProduct(int id) async {
    final db = await database;
    // Archive instead of physically deleting: movement history keeps its product reference.
    await db.update('products', {'is_archived': 1, 'sync_dirty': 1},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, Object?>> exportData() async {
    final db = await database;
    return {
      'format': 'stockflow-backup-v1',
      'exported_at': DateTime.now().toIso8601String(),
      'products': await db.query('products'),
      'movements': await db.query('movements'),
      'expenses': await db.query('expenses'),
    };
  }

  Future<void> importData(Map<String, dynamic> data) async {
    StockRules.validateBackup(data);
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('movements');
      await txn.delete('expenses');
      await txn.delete('products');
      for (final row in (data['products'] as List)) {
        await txn.insert('products', Map<String, Object?>.from(row as Map));
      }
      for (final row in (data['movements'] as List)) {
        await txn.insert('movements', Map<String, Object?>.from(row as Map));
      }
      for (final row in (data['expenses'] as List)) {
        await txn.insert('expenses', Map<String, Object?>.from(row as Map));
      }
    });
  }

  Future<void> addExpense(String title, int amount) async {
    await (await database).insert('expenses', {
      'title': title, 'amount': amount, 'created_at': DateTime.now().toIso8601String(), 'sync_dirty': 1,
    });
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  List<Map<String, Object?>> products = [];
  List<Map<String, Object?>> movements = [];
  List<Map<String, Object?>> expenses = [];
  bool loading = true;
  String productQuery = '';
  String transactionFilter = 'ALL';
  DateTime? reportStart;
  DateTime? reportEnd;
  Offset _mascotOffset = Offset.zero;

  Future<void> _playMascotSound() async {
    await SystemSound.play(SystemSoundType.click);
    await HapticFeedback.lightImpact();
  }

  @override
  void initState() { super.initState(); refresh(); }

  Future<void> refresh() async {
    final db = StockDb.instance;
    String? syncError;
    try {
      await StockCloudSync.instance.sync(await db.database);
    } catch (e) {
      syncError = e.toString().replaceFirst('Exception: ', '');
    }
    final result = await Future.wait([db.products(), db.movements(), db.expenses()]);
    if (!mounted) return;
    setState(() {
      products = result[0]; movements = result[1]; expenses = result[2]; loading = false;
    });
    if (syncError != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sinkronisasi cloud gagal: $syncError')));
    }
  }

  int get stockUnits => products.fold(0, (a, e) => a + ((e['stock'] as int?) ?? 0));
  int get stockValue => products.fold(0, (a, e) => a + ((e['stock'] as int) * (e['cost'] as int)));
  int get revenue => movements.where((e) => e['type'] == 'OUT' && (e['is_void'] as int? ?? 0) == 0).fold(0, (a, e) => a + ((e['actual_received'] as int?) ?? (e['total'] as int))); 
  int get expectedRevenue => movements.where((e) => e['type'] == 'OUT' && (e['is_void'] as int? ?? 0) == 0).fold(0, (a, e) => a + (e['total'] as int));
  int get cogs => movements.where((e) => e['type'] == 'OUT' && (e['is_void'] as int? ?? 0) == 0).fold(0, (a, e) => a + ((e['qty'] as int) * (e['unit_cost'] as int)));
  int get grossProfit => movements.where((e) => e['type'] == 'OUT' && (e['is_void'] as int? ?? 0) == 0).fold(0, (a, e) => a + (e['profit'] as int));
  List<Map<String, Object?>> get reportMovements => movements.where((e) {
    if ((e['is_void'] as int? ?? 0) == 1) return false;
    final dt = DateTime.tryParse(e['created_at'] as String? ?? '');
    if (dt == null) return false;
    final start = reportStart == null ? null : DateTime(reportStart!.year, reportStart!.month, reportStart!.day);
    final end = reportEnd == null ? null : DateTime(reportEnd!.year, reportEnd!.month, reportEnd!.day, 23, 59, 59);
    return (start == null || !dt.isBefore(start)) && (end == null || !dt.isAfter(end));
  }).toList();
  int get expenseTotal => expenses.fold(0, (a, e) => a + (e['amount'] as int));
  int get lowStock => products.where((e) => (e['min_stock'] as int) > 0 && (e['stock'] as int) <= (e['min_stock'] as int)).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Container(width: 34, height: 34, decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.inventory_2_rounded, color: Colors.white, size: 19)),
          const SizedBox(width: 10),
          const Text('StockFlow', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.5)),
        ]),
        actions: [
          IconButton(onPressed: refresh, icon: const Icon(Icons.cloud_sync_rounded), tooltip: 'Sinkronkan data'),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'sync') await refresh();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'sync', child: ListTile(leading: Icon(Icons.cloud_sync), title: Text('Sinkronkan sekarang'))),
            ],
          ),
        ],
      ),
      body: loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
        onRefresh: refresh,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                child: Opacity(
                  key: ValueKey<int>(tab),
                  opacity: 0.32,
                  child: Image.asset(
                    [
                      'assets/wallpapers/ringkasan.gif',
                      'assets/wallpapers/produk.gif',
                      'assets/wallpapers/transaksi.gif',
                      'assets/wallpapers/keuangan.gif',
                    ][tab],
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.34),
              ),
            ),
            IndexedStack(index: tab, children: [
              _dashboard(), _productPage(), _transactionPage(), _financePage(),
            ]),
          ],
        ),
      ),
      floatingActionButton: tab == 1 && StockWorkspace.instance.canManageTeam ? FloatingActionButton.extended(
        onPressed: addProductDialog, icon: const Icon(Icons.add), label: const Text('Tambah produk'),
      ) : tab == 2 ? FloatingActionButton.extended(
        onPressed: movementDialog, icon: const Icon(Icons.swap_vert_rounded), label: const Text('Catat stok'),
      ) : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'Ringkasan'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Produk'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Transaksi'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'Keuangan'),
        ],
      ),
    );
  }

  Widget _dashboard() => ListView(padding: const EdgeInsets.all(16), children: [
    Card(
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFFFFE5EF),
      child: SizedBox(
        height: 184,
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Selamat datang 👋', style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF8F365C))),
                  const SizedBox(height: 5),
                  Text('Semangat kelola stok hari ini!',
                    style: TextStyle(fontSize: 12, color: Colors.pink.shade800)),
                  const SizedBox(height: 6),
                  Text(DateFormat('EEEE, dd MMMM yyyy', 'id_ID').format(DateTime.now()),
                    style: TextStyle(fontSize: 10, color: Colors.pink.shade700)),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 154,
            height: 176,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _playMascotSound,
              onPanStart: (_) => _playMascotSound(),
              onPanUpdate: (details) => setState(() {
                _mascotOffset = Offset(
                  (_mascotOffset.dx + details.delta.dx).clamp(-8.0, 8.0),
                  (_mascotOffset.dy + details.delta.dy).clamp(-6.0, 6.0),
                );
              }),
              child: Center(
                child: Transform.translate(
                  offset: _mascotOffset,
                  child: SizedBox(
                    width: 108,
                    height: 132,
                    child: Image.asset(
                      'assets/sakura_mascot.gif',
                      fit: BoxFit.contain,
                      alignment: Alignment.center,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => const Icon(Icons.local_florist, size: 58, color: Color(0xFFEC78A8)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    ),
    const SizedBox(height: 18),
    GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.42, children: [
        _metric('Total produk', '${products.length}', Icons.inventory_2_outlined, const Color(0xFF2563EB)),
        _metric('Unit tersedia', '$stockUnits', Icons.warehouse_outlined, const Color(0xFF0D9488)),
        _metric('Nilai persediaan', money.format(stockValue), Icons.payments_outlined, const Color(0xFF7C3AED)),
        _metric('Produk stok rendah', '$lowStock', Icons.warning_amber_rounded, const Color(0xFFEA580C)),
      ]),
    const SizedBox(height: 18),
    _sectionCard('Performa penjualan', [
      _line('Uang aktual diterima', money.format(revenue)),
      _line('Uang seharusnya diterima', money.format(expectedRevenue)),
      _line('Seharusnya keuntungan diterima', money.format(grossProfit), positive: grossProfit >= 0),
      _line('HPP terjual', money.format(cogs)),
      _line('Laba kotor', money.format(grossProfit), positive: grossProfit >= 0),
    ]),
    const SizedBox(height: 18),
    _sectionCard('Aktivitas terbaru', movements.isEmpty
      ? [const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Belum ada transaksi. Mulai dengan menambahkan produk.'))]
      : movements.take(4).map(_movementTile).toList()),
  ]);

  Widget _metric(String label, String value, IconData icon, Color color) => Card(child: Padding(
    padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(11)),
        child: Icon(icon, color: color, size: 20)),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      ]),
    ]),
  ));

  Widget _sectionCard(String title, List<Widget> children) => Card(child: Padding(
    padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10), ...children,
    ]),
  ));

  Widget _line(String label, String value, {bool? positive}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [
      Expanded(child: Text(label, style: TextStyle(color: Colors.grey.shade700))),
      Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: positive == null ? null : (positive ? Colors.green : Colors.red))),
    ]),
  );

  Widget _productPage() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('Daftar produk', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
    const SizedBox(height: 4), Text('${products.length} produk terdaftar', style: TextStyle(color: Colors.grey.shade600)),
    const SizedBox(height: 12),
    TextField(
      onChanged: (v) => setState(() => productQuery = v.toLowerCase()),
      decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari nama, SKU, kategori...'),
    ),
    const SizedBox(height: 14),
    if (products.isEmpty) _empty('Belum ada produk', 'Tambahkan produk pertama untuk mulai mengelola stok.'),
    ...products.where((e) => '${e['name']} ${e['sku']} ${e['category']}'.toLowerCase().contains(productQuery)).map((e) {
      final stock = e['stock'] as int; final min = e['min_stock'] as int;
      return Card(child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        leading: CircleAvatar(backgroundColor: const Color(0xFFEAF0FF), child: const Icon(Icons.inventory_2_outlined, color: Color(0xFF2563EB))),
        title: Text(e['name'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${e['sku']} • Modal ${money.format(e['cost'])}\nJual ${money.format(e['price'])}', style: const TextStyle(height: 1.5)),
        isThreeLine: true,
        onTap: () => editProductDialog(e),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('$stock', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text('unit', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
          if (min > 0 && stock <= min) const Text('Menipis', style: TextStyle(fontSize: 10, color: Colors.deepOrange)),
        ]),
      ));
    }),
  ]);

  Widget _transactionPage() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('Riwayat transaksi', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
    const SizedBox(height: 4), Text('${movements.length} aktivitas tercatat • tekan lama transaksi untuk membatalkan', style: TextStyle(color: Colors.grey.shade600)),
    const SizedBox(height: 12),
    SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'ALL', label: Text('Semua')),
        ButtonSegment(value: 'IN', label: Text('Masuk')),
        ButtonSegment(value: 'OUT', label: Text('Keluar')),
      ],
      selected: {transactionFilter},
      onSelectionChanged: (v) => setState(() => transactionFilter = v.first),
    ),
    const SizedBox(height: 14),
    if (movements.isEmpty) _empty('Belum ada transaksi', 'Catat stok masuk atau penjualan melalui tombol di bawah.'),
    ...movements.where((e) => transactionFilter == 'ALL' || e['type'] == transactionFilter).map(_movementTile),
  ]);

  Widget _movementTile(Map<String, Object?> e) {
    final incoming = e['type'] == 'IN';
    final cancelled = (e['is_void'] as int? ?? 0) == 1;
    final dt = DateTime.tryParse(e['created_at'] as String? ?? '');
    return Card(child: ListTile(
      leading: CircleAvatar(backgroundColor: cancelled ? Colors.grey.shade200 : incoming ? const Color(0xFFE4F7ED) : const Color(0xFFFFECEC),
        child: Icon(cancelled ? Icons.block : incoming ? Icons.south_west_rounded : Icons.north_east_rounded, color: cancelled ? Colors.grey : incoming ? Colors.green : Colors.red)),
      title: Text(e['product_name'] as String, style: TextStyle(fontWeight: FontWeight.w700, decoration: cancelled ? TextDecoration.lineThrough : null)),
      subtitle: Text('${cancelled ? 'DIBATALKAN • ' : ''}${incoming ? 'Stok masuk' : 'Penjualan'} • ${dt == null ? '-' : dateFmt.format(dt)}${incoming ? '' : '\\nAktual: ${money.format((e['actual_received'] as int?) ?? (e['total'] as int))} • Selisih: ${money.format(((e['actual_received'] as int?) ?? (e['total'] as int)) - (e['total'] as int))}'}'),
      trailing: cancelled ? const Text('Batal', style: TextStyle(color: Colors.grey)) : Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text('${incoming ? '+' : '-'}${e['qty']}', style: TextStyle(fontWeight: FontWeight.w800, color: incoming ? Colors.green : Colors.red)),
        Text(money.format(e['total']), style: const TextStyle(fontSize: 11)),
      ]),
      onLongPress: cancelled ? null : () => confirmCancelMovement(e),
    ));
  }

  Future<void> confirmCancelMovement(Map<String, Object?> item) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Batalkan transaksi?'),
      content: Text('Transaksi ${item['product_name']} • ${item['qty']} unit akan dibatalkan dan stok disesuaikan otomatis. Tindakan ini tercatat di riwayat.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Kembali')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ya, batalkan')),
      ],
    ));
    if (yes == true) {
      try {
        await StockDb.instance.cancelMovement(item['id'] as int);
        await refresh();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transaksi dibatalkan dan stok diperbarui.')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    }
  }

  Widget _financePage() => !StockWorkspace.instance.canManageFinances
    ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.lock_outline, size: 44), SizedBox(height: 12), Text('Akses keuangan terbatas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), SizedBox(height: 6), Text('Hanya Owner dan Admin yang dapat melihat biaya operasional dan laporan keuangan.', textAlign: TextAlign.center)])))
    : ListView(padding: const EdgeInsets.all(16), children: [
    const Text('Ringkasan keuangan', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
    const SizedBox(height: 14),
    _sectionCard('Penjualan & laba', [
      _line('Uang aktual diterima', money.format(revenue)),
      _line('Uang seharusnya diterima', money.format(expectedRevenue)),
      _line('HPP barang terjual', money.format(cogs)),
      _line('Seharusnya keuntungan diterima', money.format(grossProfit), positive: grossProfit >= 0),
      _line('Biaya operasional', money.format(expenseTotal)),
      const Divider(),
      _line('Laba bersih', money.format(grossProfit - expenseTotal), positive: grossProfit - expenseTotal >= 0),
    ]),
    const SizedBox(height: 14),
    _sectionCard('Aset persediaan', [
      _line('Unit tersisa', '$stockUnits unit'),
      _line('Nilai modal stok tersisa', money.format(stockValue)),
      const Text('Stok yang belum terjual tetap dihitung sebagai aset persediaan, bukan kerugian.', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]),
    const SizedBox(height: 14),
    FilledButton.icon(onPressed: expenseDialog, icon: const Icon(Icons.add), label: const Text('Tambah biaya operasional')),
    const SizedBox(height: 8),
    if (expenses.isNotEmpty) ...[
      const Text('Biaya tercatat', style: TextStyle(fontWeight: FontWeight.w800)),
      ...expenses.map((e) => ListTile(title: Text(e['title'] as String), trailing: Text(money.format(e['amount'])))),
    ],
    const SizedBox(height: 16),
    const Text('Laporan transaksi', style: TextStyle(fontWeight: FontWeight.w800)),
    const SizedBox(height: 8),
    Row(children: [
      Expanded(child: OutlinedButton(onPressed: () => chooseReportDate(true), child: Text(reportStart == null ? 'Dari tanggal' : dateFmt.format(reportStart!)))),
      const SizedBox(width: 8),
      Expanded(child: OutlinedButton(onPressed: () => chooseReportDate(false), child: Text(reportEnd == null ? 'Sampai tanggal' : dateFmt.format(reportEnd!)))),
      IconButton(onPressed: () => setState(() { reportStart = null; reportEnd = null; }), icon: const Icon(Icons.clear), tooltip: 'Hapus filter'),
    ]),
    _line('Transaksi terpilih', '${reportMovements.length}'),
    _line('Omzet periode', money.format(reportMovements.where((e) => e['type'] == 'OUT').fold(0, (a, e) => a + (e['total'] as int)))),
    _line('Laba kotor periode', money.format(reportMovements.where((e) => e['type'] == 'OUT').fold(0, (a, e) => a + (e['profit'] as int)))),
    OutlinedButton.icon(onPressed: exportCsv, icon: const Icon(Icons.file_download_outlined), label: const Text('Ekspor laporan CSV')),
    OutlinedButton.icon(onPressed: exportBackup, icon: const Icon(Icons.backup_outlined), label: const Text('Simpan backup JSON')),
    OutlinedButton.icon(onPressed: importBackup, icon: const Icon(Icons.restore_outlined), label: const Text('Impor backup JSON')),
    OutlinedButton.icon(onPressed: calculatorDialog, icon: const Icon(Icons.calculate_outlined), label: const Text('Kalkulator keuntungan')),
  ]);

  Widget _empty(String title, String subtitle) => Card(child: Padding(
    padding: const EdgeInsets.all(24), child: Column(children: [
      Icon(Icons.inventory_2_outlined, size: 42, color: Colors.grey.shade400),
      const SizedBox(height: 10), Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4), Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
    ]),
  ));

  Future<void> editProductDialog(Map<String, Object?> item) async {
    final name = TextEditingController(text: item['name'] as String);
    final sku = TextEditingController(text: item['sku'] as String);
    final category = TextEditingController(text: item['category'] as String);
    final cost = TextEditingController(text: '${item['cost']}');
    final price = TextEditingController(text: '${item['price']}');
    final min = TextEditingController(text: '${item['min_stock']}');
    final id = item['id'] as int;
    final action = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Edit produk'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(name, 'Nama produk *'), _field(sku, 'SKU / kode'), _field(category, 'Kategori'),
        _field(cost, 'Harga modal saat ini', number: true), _field(price, 'Harga jual', number: true),
        _field(min, 'Batas minimum stok', number: true),
        const Text('Harga modal hanya bisa diedit saat stok kosong. Untuk stok yang tersedia, catat stok masuk dengan modal baru agar HPP dan riwayat tetap konsisten.', style: TextStyle(fontSize: 11)),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Batal')),
        TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Hapus dari stok', style: TextStyle(color: Colors.red))),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Simpan')),
      ],
    ));
    if (action == 'save' && name.text.trim().isNotEmpty) {
      try {
        await StockDb.instance.updateProduct(id, {
          'name': name.text.trim(), 'sku': sku.text.trim(), 'category': category.text.trim(),
          'cost': _int(cost.text), 'price': _int(price.text), 'min_stock': _int(min.text),
        });
        await refresh();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '').replaceFirst('Bad state: ', ''))),
        );
      }
    } else if (action == 'delete') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hapus dari daftar stok?'),
          content: Text('Produk "${item['name']}" akan disembunyikan dari daftar stok. Riwayat transaksi dan laporan lama tetap tersimpan.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Hapus produk'),
            ),
          ],
        ),
      );
      if (confirm == true) {
        try {
          await StockDb.instance.deleteProduct(id);
          await refresh();
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Produk dihapus dari daftar stok. Riwayat transaksi tetap aman.')));
        } catch (e) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
        }
      }
    }
  }

  Future<void> calculatorDialog() async {
    final qty = TextEditingController();
    final cost = TextEditingController();
    final price = TextEditingController();
    await showDialog<void>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
      final q = _int(qty.text), c = _int(cost.text), p = _int(price.text);
      final modal = q * c, omzet = q * p, profit = omzet - modal;
      return AlertDialog(
        title: const Text('Kalkulator keuntungan'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: qty, keyboardType: TextInputType.number, inputFormatters: [ThousandsSeparatorInputFormatter()], onChanged: (_) => setLocal(() {}), decoration: const InputDecoration(labelText: 'Jumlah unit')),
          TextField(controller: cost, keyboardType: TextInputType.number, inputFormatters: [ThousandsSeparatorInputFormatter()], onChanged: (_) => setLocal(() {}), decoration: const InputDecoration(labelText: 'Modal per unit (Rp)', prefixText: 'Rp ')),
          TextField(controller: price, keyboardType: TextInputType.number, inputFormatters: [ThousandsSeparatorInputFormatter()], onChanged: (_) => setLocal(() {}), decoration: const InputDecoration(labelText: 'Harga jual per unit (Rp)', prefixText: 'Rp ')),
          const Divider(),
          _line('Total modal', money.format(modal)),
          _line('Potensi omzet', money.format(omzet)),
          _line('Potensi laba kotor', money.format(profit), positive: profit >= 0),
          _line('Margin laba', q > 0 && p > 0 ? '${(profit / (q * p) * 100).toStringAsFixed(1)}%' : '0%'),
          const Text('Simulasi ini tidak mengubah stok maupun laporan keuangan.', style: TextStyle(fontSize: 11, color: Colors.grey)),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup'))],
      );
    }));
  }

  Future<void> addProductDialog() async {
    final name = TextEditingController(); final sku = TextEditingController(); final category = TextEditingController();
    final cost = TextEditingController(text: '0'); final price = TextEditingController(text: '0'); final min = TextEditingController(text: '0');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Tambah produk'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(name, 'Nama produk *'), _field(sku, 'SKU / kode'), _field(category, 'Kategori'),
        _field(cost, 'Harga modal per unit', number: true), _field(price, 'Harga jual per unit', number: true),
        _field(min, 'Batas minimum stok', number: true),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan'))],
    ));
    if (ok == true && name.text.trim().isNotEmpty) {
      await StockDb.instance.addProduct(name: name.text.trim(), sku: sku.text.trim(), category: category.text.trim(),
        cost: _int(cost.text), price: _int(price.text), minStock: _int(min.text));
      await refresh();
    }
  }

  Future<void> movementDialog() async {
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tambahkan produk terlebih dahulu.')));
      setState(() => tab = 1); return;
    }
    int selected = products.first['id'] as int; String type = 'IN';
    final qty = TextEditingController(text: '1'); final unit = TextEditingController();
    final actualReceived = TextEditingController();
    final supplier = TextEditingController(); final note = TextEditingController(); String payment = 'Tunai';
    void updateUnit() {
      final item = products.firstWhere((e) => e['id'] == selected);
      unit.text = '${type == 'IN' ? item['cost'] : item['price']}';
      if (type == 'OUT') actualReceived.text = '${_int(qty.text) * (item['price'] as int)}';
    }
    updateUnit();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) => AlertDialog(
      title: const Text('Catat pergerakan stok'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        SegmentedButton<String>(segments: const [
          ButtonSegment(value: 'IN', label: Text('Stok masuk'), icon: Icon(Icons.south_west)),
          ButtonSegment(value: 'OUT', label: Text('Penjualan'), icon: Icon(Icons.north_east)),
        ], selected: {type}, onSelectionChanged: (s) { setLocal(() { type = s.first; updateUnit(); }); }),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(initialValue: selected, isExpanded: true, decoration: const InputDecoration(labelText: 'Produk'),
          items: products.map((e) => DropdownMenuItem(value: e['id'] as int, child: Text(e['name'] as String, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) { if (v != null) setLocal(() { selected = v; updateUnit(); }); }),
        _field(qty, 'Jumlah unit', number: true, onChanged: () => setLocal(() {})), _field(unit, type == 'IN' ? 'Modal per unit' : 'Harga jual per unit', number: true, onChanged: () => setLocal(() {})),
        if (type == 'OUT') ...[
          _field(actualReceived, 'Uang aktual diterima (boleh Rp0)', number: true),
          Builder(builder: (_) {
            final expected = _int(qty.text) * _int(unit.text);
            final actual = _int(actualReceived.text);
            return Column(children: [
              _line('Uang seharusnya diterima', money.format(expected)),
              _line('Selisih pembayaran', money.format(actual - expected), positive: actual >= expected),
              _line('Seharusnya keuntungan diterima', money.format(_int(qty.text) * (_int(unit.text) - (products.firstWhere((e) => e['id'] == selected)['cost'] as int)))),
            ]);
          }),
        ],
        if (type == 'IN') _field(supplier, 'Supplier (opsional)'),
        if (type == 'OUT') DropdownButtonFormField<String>(initialValue: payment, decoration: const InputDecoration(labelText: 'Pembayaran'),
          items: ['Tunai', 'Transfer', 'QRIS', 'E-wallet', 'Lainnya'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: (v) { if (v != null) payment = v; }),
        _field(note, 'Catatan (opsional)'),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan transaksi'))],
    )));
    if (ok == true) {
      try {
        final item = products.firstWhere((e) => e['id'] == selected);
        final q = _int(qty.text); if (q <= 0) throw Exception('Jumlah harus lebih dari 0');
        await StockDb.instance.saveMovement(productId: selected, productName: item['name'] as String, type: type,
          qty: q, unitCost: type == 'IN' ? _int(unit.text) : item['cost'] as int,
          unitPrice: type == 'OUT' ? _int(unit.text) : item['price'] as int,
          actualReceived: type == 'OUT' ? _int(actualReceived.text) : null,
          supplier: supplier.text.trim(), payment: payment, note: note.text.trim());
        await refresh();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
    }
  }

  Future<void> exportCsv() async {
    final rows = <String>['Tanggal,Jenis,Produk,Jumlah,HPP per unit,Harga jual per unit,Uang seharusnya,Uang aktual,Selisih,Seharusnya keuntungan'];
    for (final e in reportMovements) {
      final dt = DateTime.tryParse(e['created_at'] as String? ?? '');
      String cell(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';
      rows.add([
        cell(dt == null ? '' : dateFmt.format(dt)),
        cell(e['type'] == 'IN' ? 'Masuk' : 'Penjualan'), cell(e['product_name']),
        e['qty'], e['unit_cost'], e['unit_price'], e['total'], (e['actual_received'] ?? e['total']), ((e['actual_received'] ?? e['total']) as int) - (e['total'] as int), e['profit'],
      ].join(','));
    }
    final content = '\uFEFF${rows.join('\n')}';
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Simpan laporan StockFlow',
      fileName: 'stockflow-laporan.csv',
      type: FileType.custom,
      allowedExtensions: ['csv'],
      bytes: Uint8List.fromList(utf8.encode(content)),
    );
    if (path != null && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Laporan CSV berhasil disimpan.')));
  }

  Future<void> exportBackup() async {
    final data = await StockDb.instance.exportData();
    final pretty = const JsonEncoder.withIndent('  ').convert(data);
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Simpan backup StockFlow',
      fileName: 'stockflow-backup.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: Uint8List.fromList(utf8.encode(pretty)),
    );
    if (path != null && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup JSON berhasil disimpan.')));
  }

  Future<void> importBackup() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['json'], withData: true,
      );
      if (result == null || result.files.single.bytes == null) return;
      final parsed = jsonDecode(utf8.decode(result.files.single.bytes!)) as Map<String, dynamic>;
      final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Ganti data dengan backup?'),
        content: const Text('Semua data lokal saat ini akan diganti dengan isi backup. Pastikan kamu sudah membuat backup terbaru.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pulihkan')),
        ],
      ));
      if (confirm == true) {
        await StockDb.instance.importData(parsed);
        await refresh();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup berhasil dipulihkan.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal memulihkan: $e')));
    }
  }

  Future<void> chooseReportDate(bool start) async {
    final current = start ? reportStart : reportEnd;
    final counterpart = start ? reportEnd : reportStart;
    final suggested = current ?? counterpart ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: suggested,
      firstDate: DateTime(2020), lastDate: DateTime(2100),
    );
    if (picked != null) setState(() {
      if (start) { reportStart = picked; if (reportEnd != null && reportEnd!.isBefore(picked)) reportEnd = picked; }
      else { reportEnd = picked; if (reportStart != null && reportStart!.isAfter(picked)) reportStart = picked; }
    });
  }

  Future<void> expenseDialog() async {
    final title = TextEditingController(); final amount = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Biaya operasional'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [_field(title, 'Nama biaya'), _field(amount, 'Nominal (Rp)', number: true)]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan'))],
    ));
    if (ok == true && title.text.trim().isNotEmpty && _int(amount.text) > 0) {
      await StockDb.instance.addExpense(title.text.trim(), _int(amount.text)); await refresh();
    }
  }

  Widget _field(TextEditingController c, String label, {bool number = false, VoidCallback? onChanged}) {
    final moneyField = number && (label.toLowerCase().contains('harga') ||
        label.toLowerCase().contains('modal') || label.toLowerCase().contains('nominal'));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        onChanged: onChanged == null ? null : (_) => onChanged(),
        keyboardType: number ? TextInputType.number : TextInputType.text,
        inputFormatters: number ? [ThousandsSeparatorInputFormatter()] : null,
        decoration: InputDecoration(labelText: label, prefixText: moneyField ? 'Rp ' : null),
      ),
    );
  }

  int _int(String value) => int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
}

class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return newValue.copyWith(text: '', selection: const TextSelection.collapsed(offset: 0));
    final formatted = digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');
    return newValue.copyWith(text: formatted, selection: TextSelection.collapsed(offset: formatted.length));
  }
}
