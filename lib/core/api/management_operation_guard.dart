/// Shared by the Docker and Package cubits of one authenticated session.
class ManagementOperationGuard {
  bool _busy = false;
  bool acquire() {
    if (_busy) return false;
    return _busy = true;
  }

  void release() => _busy = false;
}
