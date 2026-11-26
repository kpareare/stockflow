class StockRules {
  StockRules._();

  static int weightedAverageCost({
    required int currentQty,
    required int currentAverageCost,
    required int incomingQty,
    required int incomingUnitCost,
  }) {
    if (currentQty < 0 || currentAverageCost < 0 || incomingQty <= 0 || incomingUnitCost < 0) {
      throw ArgumentError('Jumlah dan biaya stok tidak valid.');
    }
    final totalQty = currentQty + incomingQty;
    return ((currentQty * currentAverageCost) + (incomingQty * incomingUnitCost)) ~/ totalQty;
  }

  static int averageCostFromInventoryValue({
    required int inventoryValue,
    required int stockQty,
  }) {
    if (inventoryValue < 0 || stockQty <= 0) {
      throw ArgumentError('Nilai persediaan atau jumlah stok tidak valid.');
    }
    return (inventoryValue / stockQty).round();
  }

  static int saleProfit({required int quantity, required int unitPrice, required int unitCost}) {
    if (quantity <= 0 || unitPrice < 0 || unitCost < 0) {
      throw ArgumentError('Data penjualan tidak valid.');
    }
    return quantity * (unitPrice - unitCost);
  }

  static void ensureCostEditAllowed({
    required int currentStock,
    required int currentCost,
    required int newCost,
  }) {
    if (currentStock > 0 && currentCost != newCost) {
      throw StateError('Harga modal tidak bisa diubah langsung saat stok masih tersedia. Catat stok masuk dengan modal baru agar HPP tetap terlacak.');
    }
  }

  static void ensureIncomingCancellationAllowed({
    required int currentStock,
    required int incomingQty,
    required bool hasLaterActiveSale,
  }) {
    if (incomingQty <= 0 || currentStock < 0) {
      throw StateError('Data stok tidak valid.');
    }
    if (currentStock < incomingQty) {
      throw StateError('Stok tersisa tidak cukup untuk membatalkan stok masuk ini. Batalkan transaksi penjualan terkait terlebih dahulu.');
    }
    if (hasLaterActiveSale) {
      throw StateError('Stok masuk ini sudah menjadi dasar transaksi penjualan berikutnya. Batalkan penjualan setelah transaksi ini terlebih dahulu.');
    }
  }

  static void validateBackup(Map<String, dynamic> data) {
    if (data['format'] != 'stockflow-backup-v1') {
      throw const FormatException('Format file backup tidak dikenali.');
    }

    List<dynamic> readList(String key) {
      final value = data[key];
      if (value is! List) throw FormatException('Bagian "$key" pada backup tidak valid.');
      return value;
    }

    int readInt(Map row, String key, {int minimum = 0}) {
      final value = row[key];
      if (value is! int || value < minimum) {
        throw FormatException('Nilai "$key" pada backup tidak valid.');
      }
      return value;
    }

    String readString(Map row, String key) {
      final value = row[key];
      if (value is! String) throw FormatException('Nilai "$key" pada backup tidak valid.');
      return value;
    }

    final products = readList('products');
    final movements = readList('movements');
    final expenses = readList('expenses');
    final productIds = <int>{};
    final movementIds = <int>{};
    final expenseIds = <int>{};

    for (final value in products) {
      if (value is! Map) throw const FormatException('Data produk pada backup tidak valid.');
      final id = readInt(value, 'id', minimum: 1);
      if (!productIds.add(id)) throw const FormatException('ID produk duplikat pada backup.');
      readString(value, 'name');
      readString(value, 'sku');
      readString(value, 'category');
      readInt(value, 'cost');
      readInt(value, 'price');
      readInt(value, 'min_stock');
      readInt(value, 'stock');
      readString(value, 'created_at');
    }

    for (final value in movements) {
      if (value is! Map) throw const FormatException('Data transaksi pada backup tidak valid.');
      final id = readInt(value, 'id', minimum: 1);
      if (!movementIds.add(id)) throw const FormatException('ID transaksi duplikat pada backup.');
      final productId = readInt(value, 'product_id', minimum: 1);
      if (!productIds.contains(productId)) throw const FormatException('Transaksi merujuk produk yang tidak ditemukan.');
      final type = readString(value, 'type');
      if (type != 'IN' && type != 'OUT') throw const FormatException('Jenis transaksi pada backup tidak valid.');
      final qty = readInt(value, 'qty', minimum: 1);
      final unitCost = readInt(value, 'unit_cost');
      final unitPrice = readInt(value, 'unit_price');
      final total = readInt(value, 'total');
      final profit = value['profit'];
      if (profit is! int) throw const FormatException('Nilai "profit" pada backup tidak valid.');
      final expectedTotal = qty * (type == 'IN' ? unitCost : unitPrice);
      final expectedProfit = type == 'OUT' ? qty * (unitPrice - unitCost) : 0;
      if (total != expectedTotal || profit != expectedProfit) {
        throw const FormatException('Perhitungan transaksi pada backup tidak konsisten.');
      }
      if (value.containsKey('is_void')) {
        final isVoid = value['is_void'];
        if (isVoid is! int || (isVoid != 0 && isVoid != 1)) {
          throw const FormatException('Status pembatalan transaksi pada backup tidak valid.');
        }
      }
      readString(value, 'product_name');
      readString(value, 'supplier');
      readString(value, 'payment');
      readString(value, 'note');
      readString(value, 'created_at');
    }

    for (final value in expenses) {
      if (value is! Map) throw const FormatException('Data biaya pada backup tidak valid.');
      final id = readInt(value, 'id', minimum: 1);
      if (!expenseIds.add(id)) throw const FormatException('ID biaya duplikat pada backup.');
      readString(value, 'title');
      readInt(value, 'amount', minimum: 1);
      readString(value, 'created_at');
    }
  }
}
