# StockFlow Public Shared Mode

StockFlow now opens directly without login. Every installation of the APK uses one shared Supabase cloud workspace.

## Apply the database migration

1. Open the Supabase project: https://supabase.com/dashboard/project/synlylkwzndjhhkuvpye
2. Open **SQL Editor**.
3. Open the repository file `supabase/public_shared_workspace.sql`.
4. Copy the entire SQL file into a new SQL query and click **Run**.
5. Confirm the query completes successfully.

This migration consolidates existing product, movement, and expense rows into one shared workspace and grants the Supabase `anon` role read/write access to those three tables.

## App behavior

- No login, registration, username, or password.
- Data is stored in Supabase and synchronized by every APK installation.
- The local SQLite database is only a cache/offline queue; Supabase is the shared source of truth.
- Internet access is required for cross-device synchronization.
- The shared dataset includes products, stock movements, and expenses.

## Important privacy warning

This is intentionally a public shared database. Anyone who has the APK or can call the Supabase public API can read, add, edit, and delete shared business records. Do not store customer personal information, passwords, payment credentials, or confidential business data in this mode. The publishable key is designed for client apps; never put a Supabase service-role key in the APK.

## Build

After the SQL migration is applied, build and install the latest APK from the repository's Android build workflow. Existing APK files do not update themselves; users must install the newly built APK.
