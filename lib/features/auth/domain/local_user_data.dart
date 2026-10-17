abstract interface class LocalUserData {
  Future<int> unsyncedCount();

  Future<void> wipe();
}