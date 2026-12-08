// The code against the frozen drift_schemas/ dumps; migration_test.dart covers
// the steps between them.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/data/db/app_database.dart';

import 'app_database/generated/schema.dart';

void main() {
  test('a new database matches the frozen schema v2', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final verifier = SchemaVerifier(GeneratedHelper());
    // Runs onCreate, then compares the result with the frozen dump.
    final fresh = AppDatabase(NativeDatabase.memory());
    addTearDown(fresh.close);
    await verifier.migrateAndValidate(
      fresh,
      2,
      options: const ValidationOptions(validateDropped: true),
    );
  });
}
