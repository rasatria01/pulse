import 'package:freezed_annotation/freezed_annotation.dart';

part 'tag.freezed.dart';

/// What a tag, a search hit or a capture can point at. Only the first three
/// take tags; odometer readings are not searched.
enum EntityType {
  transaction,
  actionItem,
  note,
  vehicle,
  serviceLog,
  odometerReading,
}

@freezed
abstract class Tag with _$Tag {
  const factory Tag({
    required String id,
    required String name,
    required String slug,
    int? color,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Tag;
}
