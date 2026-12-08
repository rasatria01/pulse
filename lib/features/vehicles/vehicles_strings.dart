/// Vehicle maintenance words, in Indonesian.
abstract final class VehiclesStrings {
  static const title = 'Kendaraan';
  static const empty = 'Belum ada kendaraan';
  static const emptyBody =
      'Tambahkan motor atau mobil untuk mengingat jadwal servisnya.';
  static const add = 'Tambah kendaraan';
  static const edit = 'Ubah kendaraan';
  static const loadFailed = 'Data kendaraan tidak bisa dimuat. Buka ulang.';
  static const saveFailed = 'Gagal menyimpan. Coba lagi.';

  // Status.
  static const aman = 'Aman';
  static const segera = 'Segera';
  static const lewat = 'Lewat';
  static const off = 'Nonaktif';
  static String allGood(int n) => '$n item aman';
  static String needsAttention(int n) => '$n item perlu perhatian';

  // Detail.
  static const items = 'Perawatan';
  static const history = 'Riwayat servis';
  static const noHistory = 'Belum ada riwayat servis.';
  static const logService = 'Catat servis';
  static const updateKm = 'Update km';
  static String currentKm(String km) => '$km km';
  static const noKm = 'Km belum diisi';
  static String readOn(String day) => 'dibaca $day';
  static String kmPerDay(String km) => '± $km km/hari';
  static String left(String what) => 'sisa $what';
  static String late(String what) => 'lewat $what';
  static String kmAmount(String km) => '$km km';
  static String days(int n) => '$n hari';
  static const or = 'atau';
  static String dueAround(String day) => 'perkiraan $day';
  static String every(String what) => 'tiap $what';
  static String months(int n) => '$n bln';
  static const baseline = 'Data awal';
  static String logLine(String km, String day) => '$km km · $day';

  // Vehicle form.
  static const name = 'Nama';
  static const alias = 'Kata pendek untuk catat cepat';
  static const aliasHint =
      'Contoh: revo. Lalu ketik “servis revo …” atau “km revo …”.';
  static const model = 'Model';
  static const lainnya = 'Lainnya';
  static const type = 'Jenis';
  static const motor = 'Motor';
  static const mobil = 'Mobil';
  static const plate = 'Plat nomor';
  static const year = 'Tahun';
  static const notes = 'Catatan';
  static const nowKm = 'Km sekarang';
  static const lastOilKm = 'Ganti oli terakhir (km)';
  static const lastServiceKm = 'Servis berkala terakhir (km)';
  static const lastOilOn = 'Tanggal ganti oli terakhir';
  static const lastServiceOn = 'Tanggal servis terakhir';
  static const unknownHint =
      'Kosongkan jika tidak tahu; dihitung dari km sekarang.';
  static const nameError = 'Isi nama kendaraan.';
  static const aliasError = 'Pakai huruf kecil atau angka, tanpa spasi.';
  static const aliasTaken = 'Kata pendek ini sudah dipakai kendaraan lain.';
  static const kmError = 'Isi km dengan angka.';
  static const lastAfterNow =
      'Servis terakhir tidak boleh melebihi km sekarang.';
  static const delete = 'Hapus kendaraan';
  static const confirmDelete = 'Ya, hapus';

  // Log service.
  static const doneOn = 'Tanggal';
  static const km = 'Km';
  static const pickItems = 'Yang dikerjakan';
  static const bengkel = 'Bengkel';
  static const note = 'Catatan';
  static const cost = 'Biaya (opsional)';
  static const wallet = 'Dompet';
  static const costError = 'Biaya tidak terbaca. Contoh: 85rb.';
  static const itemsError = 'Pilih minimal satu item.';
  static String expense(String vehicle) => 'Servis $vehicle';
  static const deleteLog = 'Hapus catatan servis?';
  static const deleteLogOnly = 'Hapus catatan saja';
  static const deleteLogAndExpense = 'Hapus juga pengeluarannya';
  static const deleteLogPlain = 'Hapus';

  // Update km.
  static const correction = 'Koreksi (km boleh turun)';
  static const kmLower =
      'Km lebih kecil dari catatan sebelumnya. Centang Koreksi bila benar.';

  // Interval.
  static const interval = 'Interval';
  static const intervalKm = 'Tiap berapa km';
  static const intervalMonths = 'Tiap berapa bulan';
  static const enabled = 'Ingatkan item ini';
  static const intervalError = 'Isi km atau bulan, angka di atas nol.';

  // Notifications.
  static String reminderBody(String item) => '$item: waktunya perawatan.';
  static const nudgeBody = 'Sudah 2 minggu km belum diupdate.';

  // Today.
  static String todayCard(int n) => '$n perawatan kendaraan perlu perhatian';
}
