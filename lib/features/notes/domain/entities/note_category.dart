enum NoteCategory {
  food('an_uong', 'Ăn uống'),
  cafe('ca_phe', 'Cà phê'),
  sightseeing('tham_quan', 'Tham quan'),
  lodging('luu_tru', 'Lưu trú'),
  shopping('mua_sam', 'Mua sắm'),
  warning('canh_bao', 'Cảnh báo'),
  other('khac', 'Khác');

  const NoteCategory(this.id, this.label);

  final String id;
  final String label;

  static NoteCategory fromId(String id) => NoteCategory.values.firstWhere(
        (NoteCategory c) => c.id == id,
        orElse: () => NoteCategory.other,
      );
}