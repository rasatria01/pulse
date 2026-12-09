// Factory maintenance schedules, bundled so the app stays offline. Pure const.
// Each vehicle gets its own copy of a model's items when it is added; later
// catalog versions never change a vehicle already set up.

/// Bump when an interval or item changes.
const catalogVersion = 1;

enum MaintenanceAction { cek, ganti, lumasi }

final class CatalogItem {
  const CatalogItem(
    this.key,
    this.label,
    this.action, {
    this.intervalKm,
    this.intervalMonths,
    this.firstKm,
    this.firstMonths,
    this.note,
  }) : assert(intervalKm != null || intervalMonths != null);

  final String key;
  final String label;
  final MaintenanceAction action;

  /// Null when only the other limit applies.
  final int? intervalKm, intervalMonths;

  /// The first service of a new vehicle (KPB), when it differs.
  final int? firstKm, firstMonths;
  final String? note;
}

final class CatalogModel {
  const CatalogModel(this.key, this.label, this.type, this.items);

  final String key;
  final String label;
  final VehicleType type;
  final List<CatalogItem> items;
}

/// Item keys the capture parser and the add-vehicle questions refer to.
abstract final class ItemKeys {
  static const oli = 'oli_mesin';
  static const servis = 'servis_berkala';
  static const rantai = 'rantai';
  static const rem = 'kampas_rem';
  static const minyakRem = 'minyak_rem';
  static const saringanUdara = 'saringan_udara';
  static const busi = 'busi';
  static const banAkiLampu = 'ban_aki_lampu';
  static const karburator = 'setel_karburator';
  static const filterOli = 'filter_oli';
  static const saringanUdaraCek = 'saringan_udara_cek';
  static const radiator = 'air_radiator';
  static const transmisi = 'oli_transmisi_gardan';
  static const filterBensin = 'filter_bensin';
  static const vBelt = 'v_belt';
  static const ban = 'ban_spooring';
}

enum VehicleType { motor, mobil }

// Motor rule from the owner: old bikes burn oil, so oli mesin is every 1500 km.
const _oliMotor = CatalogItem(
  ItemKeys.oli,
  'Oli mesin',
  MaintenanceAction.ganti,
  intervalKm: 1500,
  intervalMonths: 4,
  firstKm: 1000,
  firstMonths: 2,
);
const _servis = CatalogItem(
  ItemKeys.servis,
  'Servis berkala (klep, kopling, stasioner)',
  MaintenanceAction.cek,
  intervalKm: 4000,
  intervalMonths: 4,
  firstKm: 1000,
  firstMonths: 2,
);
const _rantai = CatalogItem(
  ItemKeys.rantai,
  'Rantai roda',
  MaintenanceAction.lumasi,
  intervalKm: 500,
  note: 'Cek kekencangan dan lumasi.',
);
const _remMotor = CatalogItem(
  ItemKeys.rem,
  'Kampas / sepatu rem',
  MaintenanceAction.cek,
  intervalKm: 4000,
  note: 'Ganti kalau indikator aus sudah di batas.',
);
const _minyakRemMotor = CatalogItem(
  ItemKeys.minyakRem,
  'Minyak rem',
  MaintenanceAction.ganti,
  intervalMonths: 24,
);
const _busiMotor = CatalogItem(
  ItemKeys.busi,
  'Busi',
  MaintenanceAction.ganti,
  intervalKm: 8000,
);
const _banAkiLampu = CatalogItem(
  ItemKeys.banAkiLampu,
  'Ban, aki, lampu',
  MaintenanceAction.cek,
  intervalKm: 4000,
);

// TODO(satria): check busi and saringan udara intervals against the owner's
// manuals of the Revo FI and the Supra X 125 FI; these are common bebek values.
const _bebek = [
  _oliMotor,
  _servis,
  _rantai,
  _remMotor,
  _minyakRemMotor,
  CatalogItem(
    ItemKeys.saringanUdara,
    'Saringan udara',
    MaintenanceAction.ganti,
    intervalKm: 16000,
  ),
  _busiMotor,
  _banAkiLampu,
];

// The Revo FI shares the bebek schedule except for the air filter, which is
// replaced every 10,000 km. The AHM owner's manual's air filter row could not
// be read (its table symbols were lost), so this is the owner's own value.
const _revo = [
  _oliMotor,
  _servis,
  _rantai,
  _remMotor,
  _minyakRemMotor,
  CatalogItem(
    ItemKeys.saringanUdara,
    'Saringan udara',
    MaintenanceAction.ganti,
    intervalKm: 10000,
  ),
  _busiMotor,
  _banAkiLampu,
];

// TODO(satria): check the Megapro values, saringan udara above all, against the
// owner's manual.
const _megapro = [
  _oliMotor,
  _servis,
  CatalogItem(
    ItemKeys.karburator,
    'Setel karburator',
    MaintenanceAction.cek,
    intervalKm: 4000,
    intervalMonths: 4,
  ),
  _rantai,
  _remMotor,
  _minyakRemMotor,
  CatalogItem(
    ItemKeys.saringanUdara,
    'Saringan udara',
    MaintenanceAction.ganti,
    intervalKm: 12000,
  ),
  _busiMotor,
  _banAkiLampu,
];

// TODO(satria): check every Kijang value against the owner's manual. The 7K-E
// has a timing chain, so there is no timing belt item.
const _kijang = [
  CatalogItem(
    ItemKeys.oli,
    'Oli mesin',
    MaintenanceAction.ganti,
    intervalKm: 5000,
    intervalMonths: 6,
  ),
  CatalogItem(
    ItemKeys.filterOli,
    'Filter oli',
    MaintenanceAction.ganti,
    intervalKm: 10000,
    intervalMonths: 12,
  ),
  CatalogItem(
    ItemKeys.saringanUdaraCek,
    'Saringan udara (cek)',
    MaintenanceAction.cek,
    intervalKm: 10000,
  ),
  CatalogItem(
    ItemKeys.saringanUdara,
    'Saringan udara (ganti)',
    MaintenanceAction.ganti,
    intervalKm: 20000,
  ),
  CatalogItem(
    ItemKeys.busi,
    'Busi',
    MaintenanceAction.ganti,
    intervalKm: 20000,
  ),
  CatalogItem(
    ItemKeys.rem,
    'Kampas rem',
    MaintenanceAction.cek,
    intervalKm: 10000,
    intervalMonths: 6,
  ),
  CatalogItem(
    ItemKeys.minyakRem,
    'Minyak rem',
    MaintenanceAction.ganti,
    intervalKm: 40000,
    intervalMonths: 24,
  ),
  CatalogItem(
    ItemKeys.radiator,
    'Air radiator (coolant)',
    MaintenanceAction.ganti,
    intervalKm: 40000,
    intervalMonths: 24,
  ),
  CatalogItem(
    ItemKeys.transmisi,
    'Oli transmisi & gardan',
    MaintenanceAction.ganti,
    intervalKm: 40000,
    intervalMonths: 24,
  ),
  CatalogItem(
    ItemKeys.filterBensin,
    'Filter bensin',
    MaintenanceAction.ganti,
    intervalKm: 40000,
  ),
  CatalogItem(
    ItemKeys.vBelt,
    'Tali kipas / V-belt',
    MaintenanceAction.cek,
    intervalKm: 10000,
  ),
  CatalogItem(
    ItemKeys.ban,
    'Ban, spooring, balancing',
    MaintenanceAction.cek,
    intervalKm: 10000,
  ),
];

const lainnyaKey = 'lainnya';

const catalogModels = [
  CatalogModel(
    'honda_revo_fi_2015',
    // The key keeps "2015": saved vehicles refer to it.
    'Honda Revo FI 110 (2017)',
    VehicleType.motor,
    _revo,
  ),
  CatalogModel(
    'honda_supra_x_125_fi_2015',
    'Honda Supra X 125 FI (2015)',
    VehicleType.motor,
    _bebek,
  ),
  CatalogModel(
    'honda_megapro_2013',
    'Honda New Megapro 150 (2013, karburator)',
    VehicleType.motor,
    _megapro,
  ),
  CatalogModel(
    'toyota_kijang_lgx_1_8_2002',
    'Toyota Kijang LGX 1.8 (2002, 7K-E)',
    VehicleType.mobil,
    _kijang,
  ),
  CatalogModel(lainnyaKey, 'Lainnya (motor bebek)', VehicleType.motor, _bebek),
];

/// The model for [key]; the generic schedule for null or an unknown key.
CatalogModel catalogModel(String? key) =>
    catalogModels.where((m) => m.key == key).firstOrNull ?? catalogModels.last;

/// What a new vehicle starts with: its model's items, or for Lainnya the
/// generic schedule of its type.
List<CatalogItem> catalogItems(String? modelKey, VehicleType type) {
  final model = catalogModels.where((m) => m.key == modelKey).firstOrNull;
  if (model != null && model.key != lainnyaKey) return model.items;
  return type == VehicleType.mobil ? _kijang : _bebek;
}
