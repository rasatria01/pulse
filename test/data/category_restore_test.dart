import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/core/failures.dart';
import 'package:pulse/domain/entities/category.dart';

import 'support.dart';

void main() {
  test('only the same name brings an archived category back', () async {
    final h = Harness();
    addTearDown(h.db.close);
    CategoryInput input(String name) => CategoryInput(
      name: name,
      slug: 'pets',
      kind: CategoryKind.outcome,
      color: 1,
      icon: 'tag',
    );
    final pets = await h.categories.create(input('Pets'));
    await h.categories.archive(pets.id);

    await expectLater(
      h.categories.create(input('Jajan')),
      throwsA(isA<ConflictFailure>()),
    );
    final back = await h.categories.create(input('pets'));
    expect(back.id, pets.id);
    expect(back.isArchived, isFalse);

    CategoryInput meal(String name) => CategoryInput(
      name: name,
      slug: 'makan-siang',
      kind: CategoryKind.outcome,
      color: 1,
      icon: 'tag',
    );
    final lunch = await h.categories.create(meal('Makan siang'));
    await h.categories.archive(lunch.id);
    expect((await h.categories.create(meal('makan-siang'))).id, lunch.id);
  });
}
