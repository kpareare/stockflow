# StockFlow Android

A Flutter-based, offline-first inventory and sales manager for Android. Data is stored locally with SQLite; no account or internet connection is required for day-to-day use.

## Current MVP

- Dashboard: product count, available units, inventory value, low-stock count, revenue and gross profit.
- Product registration, editing, deletion safeguards, and search by name/SKU/category.
- Stock-in and sales transactions with quantity validation (negative stock is blocked).
- Transaction history with incoming/outgoing filters.
- Finance summary: revenue, cost of goods sold, gross profit, operating expenses, net profit and remaining inventory value.
- Weighted-average inventory costing. Each sale stores the cost basis used at the time, so later stock receipts do not rewrite past sale profit. Direct cost edits are locked while stock remains; add a stock receipt to record a new unit cost.
- Standalone profit calculator that does not change inventory or actual finance records.
- Date-range transaction report with CSV file export.
- JSON backup file export and restore through Android's file picker.
- Transaction cancellation with stock reversal and an audit trail; incoming-stock cancellation is blocked when remaining stock is insufficient or a later active sale depends on it.
- Backup validation checks structure, unique IDs, product references, transaction totals and cancellation flags before replacing local data.
- Automated unit tests cover weighted-average HPP, inventory valuation, profit calculation, incoming-stock cancellation safeguards and backup validation.
- Indonesian Rupiah formatting and Indonesian dates.

## Data policy

The database starts completely empty. No sample products, transactions, suppliers or business values are seeded. Unsold inventory remains an asset; it is not treated as an expense. Products with transaction history or remaining stock cannot be deleted, protecting historical records and inventory integrity.

## Build an APK

The GitHub Actions workflow at `.github/workflows/build-apk.yml` generates the Android platform wrapper, analyzes the Dart project, runs automated tests, builds a release APK and uploads it as the `stockflow-release-apk` artifact.

To build locally with Flutter stable and Android Studio installed:

```bash
flutter create --platforms=android --org com.stockflow.app --project-name stockflow .
flutter pub get
flutter run
flutter build apk --release
```

The APK output is `build/app/outputs/flutter-apk/app-release.apk`.

## Next improvements

Product photos, richer daily/weekly/monthly report presets, database integration/UI tests, and a verified release build from GitHub Actions.
