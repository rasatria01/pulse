import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shad/shad.dart';

import '../../app/di.dart';
import '../../core/failures.dart';
import '../../core/local_date.dart';
import '../../core/routes.dart';
import '../../core/rupiah.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/maintenance/catalog.dart';
import '../../domain/parser/amount_rules.dart' show readAmount;
import '../../ui/planner/form_fields.dart';
import '../../ui/strings.dart';
import '../../ui/widgets/widgets.dart';
import 'vehicle_format.dart';
import 'vehicles_strings.dart';

final _aliasShape = RegExp(r'^[a-z0-9_-]+$');

/// Busy flag, error line and the save wrapper every sheet here shares.
mixin _Form<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;
  String? error;

  void fail(String message) => setState(() {
    busy = false;
    error = message;
  });

  /// Runs [write] and closes the sheet; [failed] words an AppFailure.
  Future<void> submit(
    Future<void> Function() write, {
    String Function(AppFailure)? failed,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await write();
      if (mounted) Navigator.of(context).pop();
    } on AppFailure catch (e) {
      if (mounted) fail(failed?.call(e) ?? VehiclesStrings.saveFailed);
    }
  }

  Widget input(
    String label,
    TextEditingController controller, {
    String? hint,
    bool number = false,
  }) => PField(
    label: label,
    child: Semantics(
      label: label,
      child: ShadInput(
        key: ValueKey(label),
        controller: controller,
        keyboardType: number ? TextInputType.number : null,
        placeholder: hint == null ? null : Text(hint),
      ),
    ),
  );

  Widget form(List<Widget> children) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: MelaSpace.s3,
    children: [
      ...children,
      if (error case final message?)
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: MelaText.caption.copyWith(
              color: ShadTheme.of(context).colorScheme.destructive,
            ),
          ),
        ),
    ],
  );
}

/// Adds a vehicle, or edits [vehicle].
class VehicleSheet extends ConsumerStatefulWidget {
  const VehicleSheet({super.key, this.vehicle});

  final Vehicle? vehicle;

  @override
  ConsumerState<VehicleSheet> createState() => _VehicleSheetState();
}

class _VehicleSheetState extends ConsumerState<VehicleSheet>
    with _Form<VehicleSheet> {
  late final Vehicle? _old = widget.vehicle;
  late final _name = TextEditingController(text: _old?.name);
  late final _alias = TextEditingController(text: _old?.alias);
  late final _plate = TextEditingController(text: _old?.plate);
  late final _year = TextEditingController(text: '${_old?.year ?? ''}');
  late final _notes = TextEditingController(text: _old?.notes);
  final _km = TextEditingController();
  final _oilKm = TextEditingController();
  final _serviceKm = TextEditingController();
  LocalDate? _oilOn, _serviceOn;
  late String _model = _old?.modelKey ?? catalogModels.first.key;
  late VehicleType _type = _old?.type ?? VehicleType.motor;
  bool _confirmDelete = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _alias,
      _plate,
      _year,
      _notes,
      _km,
      _oilKm,
      _serviceKm,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    var alias = _alias.text.trim().toLowerCase();
    if (alias.isEmpty) {
      alias = name
          .toLowerCase()
          .split(' ')
          .last
          .replaceAll(RegExp('[^a-z0-9_-]'), '');
    }
    final yearText = _year.text.trim();
    final year = yearText.isEmpty ? null : int.tryParse(yearText);
    if (name.isEmpty) return fail(VehiclesStrings.nameError);
    if (!_aliasShape.hasMatch(alias)) return fail(VehiclesStrings.aliasError);
    if (yearText.isNotEmpty && year == null) {
      return fail(VehiclesStrings.saveFailed);
    }
    final known = catalogModels.where((m) => m.key == _model).firstOrNull;
    final input = VehicleInput(
      name: name,
      alias: alias,
      modelKey: _model == lainnyaKey ? null : _model,
      type: known != null && known.key != lainnyaKey ? known.type : _type,
      plate: _plate.text,
      year: year,
      notes: _notes.text,
    );
    final service = ref.read(vehicleServiceProvider);
    String failed(AppFailure e) => e is ConflictFailure
        ? VehiclesStrings.aliasTaken
        : VehiclesStrings.saveFailed;
    final old = _old;
    if (old != null) {
      return submit(() => service.edit(old.id, input), failed: failed);
    }

    final km = parseKm(_km.text);
    if (km == null) return fail(VehiclesStrings.kmError);
    final today = ref.read(clockProvider).today();
    KmOn? last(TextEditingController text, LocalDate? on) {
      final value = parseKm(text.text);
      return value == null ? null : (km: value, on: on ?? today);
    }

    final oil = last(_oilKm, _oilOn), serviced = last(_serviceKm, _serviceOn);
    for (final (text, value) in [(_oilKm, oil), (_serviceKm, serviced)]) {
      if (text.text.trim().isNotEmpty && value == null) {
        return fail(VehiclesStrings.kmError);
      }
      if (value != null && value.km > km) {
        return fail(VehiclesStrings.lastAfterNow);
      }
    }
    await submit(
      () => service.create(
        input,
        currentKm: km,
        lastOil: oil,
        lastService: serviced,
        baselineNote: VehiclesStrings.baseline,
      ),
      failed: failed,
    );
  }

  /// Closes the sheet and leaves the deleted vehicle's screen.
  Future<void> _delete(String id) async {
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    setState(() => busy = true);
    try {
      await ref.read(vehicleServiceProvider).delete(id);
    } on AppFailure {
      if (mounted) fail(VehiclesStrings.saveFailed);
      return;
    }
    navigator.pop();
    router.go(Routes.vehicles);
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final old = _old;
    final isNew = old == null;
    return PSheet(
      title: isNew ? VehiclesStrings.add : VehiclesStrings.edit,
      footer: [
        PButton.primary(
          label: MelaStrings.save,
          onPressed: busy ? null : _save,
        ),
      ],
      child: form([
        input(VehiclesStrings.name, _name, hint: 'Revo merah'),
        input(VehiclesStrings.alias, _alias, hint: 'revo'),
        Text(VehiclesStrings.aliasHint, style: MelaText.caption),
        if (isNew) ...[
          PField(
            label: VehiclesStrings.model,
            child: Wrap(
              spacing: MelaSpace.s2,
              runSpacing: MelaSpace.s2,
              children: [
                for (final m in catalogModels)
                  PChip(
                    field: VehiclesStrings.model,
                    label: m.key == lainnyaKey
                        ? VehiclesStrings.lainnya
                        : m.label,
                    selected: m.key == _model,
                    onPressed: () => setState(() => _model = m.key),
                  ),
              ],
            ),
          ),
          if (_model == lainnyaKey)
            PChoiceField<VehicleType>(
              label: VehiclesStrings.type,
              options: [for (final t in VehicleType.values) (t, typeLabel(t))],
              value: _type,
              onChanged: (t) => setState(() => _type = t),
            ),
          input(VehiclesStrings.nowKm, _km, number: true),
          Text(VehiclesStrings.unknownHint, style: MelaText.caption),
          input(VehiclesStrings.lastOilKm, _oilKm, number: true),
          PDateField(
            label: VehiclesStrings.lastOilOn,
            value: _oilOn,
            today: today,
            onChanged: (d) => setState(() => _oilOn = d),
          ),
          input(VehiclesStrings.lastServiceKm, _serviceKm, number: true),
          PDateField(
            label: VehiclesStrings.lastServiceOn,
            value: _serviceOn,
            today: today,
            onChanged: (d) => setState(() => _serviceOn = d),
          ),
        ],
        input(VehiclesStrings.plate, _plate),
        input(VehiclesStrings.year, _year, number: true),
        input(VehiclesStrings.notes, _notes),
        if (!isNew)
          Align(
            alignment: Alignment.centerLeft,
            child: _confirmDelete
                ? PButton.destructive(
                    label: VehiclesStrings.confirmDelete,
                    onPressed: busy ? null : () => _delete(old.id),
                  )
                : PButton.outline(
                    label: VehiclesStrings.delete,
                    onPressed: () => setState(() => _confirmDelete = true),
                  ),
          ),
      ]),
    );
  }
}

/// Logs a service of the vehicle in [overview].
class LogServiceSheet extends ConsumerStatefulWidget {
  const LogServiceSheet({super.key, required this.overview});

  final VehicleOverview overview;

  @override
  ConsumerState<LogServiceSheet> createState() => _LogServiceSheetState();
}

class _LogServiceSheetState extends ConsumerState<LogServiceSheet>
    with _Form<LogServiceSheet> {
  late final _km = TextEditingController(
    text: '${widget.overview.readings.firstOrNull?.km ?? ''}',
  );
  final _bengkel = TextEditingController();
  final _note = TextEditingController();
  final _cost = TextEditingController();
  late LocalDate _on = ref.read(clockProvider).today();
  final _items = <String>{};
  String? _walletId;

  @override
  void initState() {
    super.initState();
    // Whatever is due is the likeliest work.
    _items.addAll([for (final d in widget.overview.attention) d.item.id]);
    _cost.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_km, _bengkel, _note, _cost]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final km = parseKm(_km.text);
    if (km == null) return fail(VehiclesStrings.kmError);
    if (_items.isEmpty) return fail(VehiclesStrings.itemsError);
    final costText = _cost.text.trim().toLowerCase();
    final cost = costText.isEmpty ? null : readAmount(costText)?.value;
    if (costText.isNotEmpty && cost == null) {
      return fail(VehiclesStrings.costError);
    }
    final vehicle = widget.overview.vehicle;
    await submit(
      () => ref
          .read(vehicleServiceProvider)
          .logService(
            ServiceLogInput(
              vehicleId: vehicle.id,
              doneOn: _on,
              km: km,
              bengkel: _bengkel.text,
              note: _note.text,
              cost: cost == null ? null : Rupiah(cost),
              itemIds: _items.toList(),
            ),
            walletId: _walletId,
            expenseDescription: VehiclesStrings.expense(vehicle.name),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final wallets = [
      for (final b in ref.watch(walletBalancesProvider).value ?? const [])
        if (!b.wallet.isArchived) b.wallet,
    ];
    final selectedWallet =
        _walletId ?? wallets.where((w) => w.isDefault).firstOrNull?.id;
    return PSheet(
      title: VehiclesStrings.logService,
      footer: [
        PButton.primary(
          label: MelaStrings.save,
          onPressed: busy ? null : _save,
        ),
      ],
      child: form([
        PDateField(
          label: VehiclesStrings.doneOn,
          value: _on,
          today: today,
          allowNone: false,
          onChanged: (d) => setState(() => _on = d ?? today),
        ),
        input(VehiclesStrings.km, _km, number: true),
        PField(
          label: VehiclesStrings.pickItems,
          child: Wrap(
            spacing: MelaSpace.s2,
            runSpacing: MelaSpace.s2,
            children: [
              for (final d in widget.overview.items)
                PChip(
                  field: VehiclesStrings.pickItems,
                  label: d.item.label,
                  icon: _items.contains(d.item.id) ? LucideIcons.check : null,
                  selected: _items.contains(d.item.id),
                  onPressed: () => setState(
                    () => _items.contains(d.item.id)
                        ? _items.remove(d.item.id)
                        : _items.add(d.item.id),
                  ),
                ),
            ],
          ),
        ),
        input(VehiclesStrings.cost, _cost, hint: '85rb'),
        if (_cost.text.trim().isNotEmpty)
          PField(
            label: VehiclesStrings.wallet,
            child: PChipRow(
              children: [
                for (final w in wallets)
                  PChip(
                    field: VehiclesStrings.wallet,
                    label: w.name,
                    dotColor: w.color,
                    selected: w.id == selectedWallet,
                    onPressed: () => setState(() => _walletId = w.id),
                  ),
              ],
            ),
          ),
        input(VehiclesStrings.bengkel, _bengkel),
        input(VehiclesStrings.note, _note),
      ]),
    );
  }
}

class UpdateKmSheet extends ConsumerStatefulWidget {
  const UpdateKmSheet({super.key, required this.vehicleId});

  final String vehicleId;

  @override
  ConsumerState<UpdateKmSheet> createState() => _UpdateKmSheetState();
}

class _UpdateKmSheetState extends ConsumerState<UpdateKmSheet>
    with _Form<UpdateKmSheet> {
  final _km = TextEditingController();
  bool _correction = false;

  @override
  void dispose() {
    _km.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final km = parseKm(_km.text);
    if (km == null) return fail(VehiclesStrings.kmError);
    await submit(
      () => ref
          .read(vehicleServiceProvider)
          .updateKm(widget.vehicleId, km, correction: _correction),
      failed: (e) => e is ValidationFailure && e.field == 'km'
          ? VehiclesStrings.kmLower
          : VehiclesStrings.saveFailed,
    );
  }

  @override
  Widget build(BuildContext context) => PSheet(
    title: VehiclesStrings.updateKm,
    footer: [
      PButton.primary(label: MelaStrings.save, onPressed: busy ? null : _save),
    ],
    child: form([
      input(VehiclesStrings.nowKm, _km, number: true),
      Wrap(
        children: [
          PChip(
            label: VehiclesStrings.correction,
            icon: _correction ? LucideIcons.check : LucideIcons.x,
            selected: _correction,
            onPressed: () => setState(() => _correction = !_correction),
          ),
        ],
      ),
    ]),
  );
}

/// Edits one item's limits.
class IntervalSheet extends ConsumerStatefulWidget {
  const IntervalSheet({super.key, required this.item});

  final MaintenanceItem item;

  @override
  ConsumerState<IntervalSheet> createState() => _IntervalSheetState();
}

class _IntervalSheetState extends ConsumerState<IntervalSheet>
    with _Form<IntervalSheet> {
  late final _km = TextEditingController(
    text: '${widget.item.intervalKm ?? ''}',
  );
  late final _months = TextEditingController(
    text: '${widget.item.intervalMonths ?? ''}',
  );
  late bool _enabled = widget.item.isEnabled;

  @override
  void dispose() {
    _km.dispose();
    _months.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final kmText = _km.text.trim(), monthsText = _months.text.trim();
    final km = kmText.isEmpty ? null : parseKm(kmText);
    final months = monthsText.isEmpty ? null : int.tryParse(monthsText);
    if ((kmText.isNotEmpty && (km == null || km == 0)) ||
        (monthsText.isNotEmpty && (months == null || months <= 0)) ||
        (km == null && months == null)) {
      return fail(VehiclesStrings.intervalError);
    }
    await submit(
      () => ref
          .read(vehicleServiceProvider)
          .setInterval(
            widget.item.id,
            km: km,
            months: months,
            enabled: _enabled,
          ),
    );
  }

  @override
  Widget build(BuildContext context) => PSheet(
    title: widget.item.label,
    footer: [
      PButton.primary(label: MelaStrings.save, onPressed: busy ? null : _save),
    ],
    child: form([
      if (widget.item.note.isNotEmpty)
        Text(widget.item.note, style: MelaText.caption),
      input(VehiclesStrings.intervalKm, _km, number: true),
      input(VehiclesStrings.intervalMonths, _months, number: true),
      Wrap(
        children: [
          PChip(
            label: VehiclesStrings.enabled,
            icon: _enabled ? LucideIcons.check : LucideIcons.x,
            selected: _enabled,
            onPressed: () => setState(() => _enabled = !_enabled),
          ),
        ],
      ),
    ]),
  );
}

/// Asks whether a log's expense goes too.
class DeleteLogSheet extends ConsumerStatefulWidget {
  const DeleteLogSheet({super.key, required this.log});

  final ServiceLog log;

  @override
  ConsumerState<DeleteLogSheet> createState() => _DeleteLogSheetState();
}

class _DeleteLogSheetState extends ConsumerState<DeleteLogSheet>
    with _Form<DeleteLogSheet> {
  Future<void> _delete({required bool withExpense}) => submit(
    () => ref
        .read(vehicleServiceProvider)
        .deleteLog(widget.log.id, withExpense: withExpense),
  );

  @override
  Widget build(BuildContext context) {
    final hasExpense = widget.log.transactionId != null;
    return PSheet(
      title: VehiclesStrings.deleteLog,
      child: form([
        Wrap(
          spacing: MelaSpace.s2,
          runSpacing: MelaSpace.s2,
          children: [
            if (hasExpense)
              PButton.destructive(
                label: VehiclesStrings.deleteLogAndExpense,
                onPressed: busy ? null : () => _delete(withExpense: true),
              ),
            PButton.outline(
              label: hasExpense
                  ? VehiclesStrings.deleteLogOnly
                  : VehiclesStrings.deleteLogPlain,
              onPressed: busy ? null : () => _delete(withExpense: false),
            ),
          ],
        ),
      ]),
    );
  }
}
