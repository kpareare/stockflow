import 'package:flutter_test/flutter_test.dart';
import 'package:stockflow/inventory_rules.dart';

Map<String, dynamic> validBackup() => {
  'format': 'stockflow-backup-v1',
  'products': [
    {
      'id': 1,
      'name': 'Produk A',
      'sku': '',
      'category': '',
      'cost': 11000,
      'price': 25000,
      'min_stock': 0,
      'stock': 2,
      'created_at': '2026-11-21T08:00:00.000',
    }
  ],
  'movements': [
    {
      'id': 1,
      'product_id': 1,
      'product_name': 'Produk A',
      'type': 'IN',
      'qty': 2,
      'unit_cost': 11000,
      'unit_price': 25000,
      'total': 22000,
      'profit': 0,
      'supplier': '',
      'payment': '',
      'note': '',
      'created_at': '2026-11-21T08:00:00.000',
      'is_void': 0,
    }
  ],
  'expenses': [],
};

void main() {
  group('StockRules weighted average costing', () {
    test('calculates weighted average cost for incoming stock', () {
      expect(
        StockRules.weightedAverageCost(
          currentQty: 10,
          currentAverageCost: 11000,
          incomingQty: 10,
          incomingUnitCost: 15000,
        ),
        13000,
      );
    });

    test('uses incoming cost when there is no current stock', () {
      expect(
        StockRules.weightedAverageCost(
          currentQty: 0,
          currentAverageCost: 0,
          incomingQty: 4,
          incomingUnitCost: 12500,
        ),
        12500,
      );
    });

    test('recalculates remaining average cost from carrying value', () {
      expect(
        StockRules.averageCostFromInventoryValue(inventoryValue: 39000, stockQty: 3),
        13000,
      );
    });

    test('calculates sale profit without mutating inventory', () {
      expect(
        StockRules.saleProfit(quantity: 4, unitPrice: 25000, unitCost: 13000),
        48000,
      );
    });
  });

  group('Product cost editing', () {
    test('allows changing cost when stock is empty', () {
      expect(
        () => StockRules.ensureCostEditAllowed(
          currentStock: 0,
          currentCost: 11000,
          newCost: 12500,
        ),
        returnsNormally,
      );
    });

    test('blocks direct cost changes while stock remains', () {
      expect(
        () => StockRules.ensureCostEditAllowed(
          currentStock: 4,
          currentCost: 11000,
          newCost: 12500,
        ),
        throwsStateError,
      );
    });

    test('allows saving other product details when cost is unchanged', () {
      expect(
        () => StockRules.ensureCostEditAllowed(
          currentStock: 4,
          currentCost: 11000,
          newCost: 11000,
        ),
        returnsNormally,
      );
    });
  });

  group('Incoming transaction cancellation', () {
    test('allows cancellation when there is stock and no later sale', () {
      expect(
        () => StockRules.ensureIncomingCancellationAllowed(
          currentStock: 8,
          incomingQty: 5,
          hasLaterActiveSale: false,
        ),
        returnsNormally,
      );
    });

    test('blocks cancellation when current stock is insufficient', () {
      expect(
        () => StockRules.ensureIncomingCancellationAllowed(
          currentStock: 2,
          incomingQty: 5,
          hasLaterActiveSale: false,
        ),
        throwsStateError,
      );
    });

    test('blocks cancellation when a later sale depends on the receipt', () {
      expect(
        () => StockRules.ensureIncomingCancellationAllowed(
          currentStock: 8,
          incomingQty: 5,
          hasLaterActiveSale: true,
        ),
        throwsStateError,
      );
    });
  });

  group('Backup validation', () {
    test('accepts a structurally valid backup', () {
      expect(() => StockRules.validateBackup(validBackup()), returnsNormally);
    });

    test('rejects unknown backup format', () {
      final data = validBackup()..['format'] = 'other';
      expect(() => StockRules.validateBackup(data), throwsFormatException);
    });

    test('rejects duplicate product IDs', () {
      final data = validBackup();
      data['products'] = [data['products'][0], data['products'][0]];
      expect(() => StockRules.validateBackup(data), throwsFormatException);
    });

    test('rejects a transaction referencing a missing product', () {
      final data = validBackup();
      data['movements'][0]['product_id'] = 99;
      expect(() => StockRules.validateBackup(data), throwsFormatException);
    });

    test('rejects inconsistent transaction totals', () {
      final data = validBackup();
      data['movements'][0]['total'] = 100;
      expect(() => StockRules.validateBackup(data), throwsFormatException);
    });

    test('accepts legacy backup movement without is_void', () {
      final data = validBackup();
      data['movements'][0].remove('is_void');
      expect(() => StockRules.validateBackup(data), returnsNormally);
    });
  });
}
