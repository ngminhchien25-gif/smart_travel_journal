/// Hive chỉ nhận khóa chuỗi ASCII dài tối đa 255 ký tự.
bool isHiveSafeKey(String key) =>
    key.isNotEmpty && key.length <= 255 && key.codeUnits.every((int u) => u < 128);
