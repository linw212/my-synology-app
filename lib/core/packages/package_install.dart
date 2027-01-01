part of 'package_cubit.dart';

enum PackageInstallAction { install, upgrade }

enum PackageInstallResult {
  confirmed,
  pending,
  busy,
  changed,
  rejected,
  denied,
  requiresDsmWizard,
  dependencyConflict,
  insufficientSpace,
  failed,
  expired,
}

// Enable independently only on builds qualified against a disposable package.
const _verifiedPackageInstalls = {
  if (bool.fromEnvironment('DSM_PACKAGE_INSTALL')) PackageInstallAction.install,
  if (bool.fromEnvironment('DSM_PACKAGE_UPGRADE')) PackageInstallAction.upgrade,
};

PackageInstallResult _mapBlocker(PackageInstallBlocker blocker) =>
    switch (blocker) {
      PackageInstallBlocker.dependencyConflict =>
        PackageInstallResult.dependencyConflict,
      PackageInstallBlocker.insufficientSpace =>
        PackageInstallResult.insufficientSpace,
      PackageInstallBlocker.requiresDsmWizard =>
        PackageInstallResult.requiresDsmWizard,
    };

String _installResultMessage(PackageInstallResult result,
        {required bool upgrade}) =>
    switch (result) {
      PackageInstallResult.confirmed => upgrade ? '套件已更新' : '套件已安装',
      PackageInstallResult.pending => '操作结果尚未确认，请刷新查看，勿重复操作',
      PackageInstallResult.busy => '另一个操作正在进行，请稍后再试',
      PackageInstallResult.changed => '套件状态已变化，请重新查看',
      PackageInstallResult.rejected => 'DSM 不支持此安装或更新请求',
      PackageInstallResult.denied => '当前账号没有访问权限，请检查 NAS 授权',
      PackageInstallResult.requiresDsmWizard => '此套件需要许可或安装向导，请前往 DSM 完成',
      PackageInstallResult.dependencyConflict => '存在依赖冲突，请前往 DSM 套件中心处理',
      PackageInstallResult.insufficientSpace => '目标存储空间不足，请前往 DSM 核对',
      PackageInstallResult.failed =>
        upgrade ? '套件更新未完成，请前往 DSM 查看' : '套件安装未完成，请前往 DSM 查看',
      PackageInstallResult.expired => '登录已失效，请重新登录',
    };

String? _volume(String location) {
  final match = RegExp(r'^/?(volume[1-9]\d*)(?:/|$)').firstMatch(location);
  if (match == null || location.split('/').any((s) => s == '..' || s == '.')) {
    return null;
  }
  return '/${match[1]}';
}

bool _stable(NasPackage item) =>
    item.status == PackageStatus.running ||
    item.status == PackageStatus.stopped;

bool _sameEntry(CatalogEntry? current, CatalogEntry selected) =>
    current != null &&
    current.id == selected.id &&
    current.name == selected.name &&
    current.version == selected.version &&
    current.source == selected.source &&
    current.sourceId == selected.sourceId;

class PackageInstallTarget {
  const PackageInstallTarget._(
      this.id, this.sourceId, this.version, this.volume, this.previous);
  final String id, sourceId, version, volume;
  final String? previous;

  bool matches(PackageList list) {
    final item = list.find(id);
    return list.complete &&
        item != null &&
        _stable(item) &&
        item.version == version &&
        version.isNotEmpty &&
        (sourceId.isEmpty || item.sourceId == sourceId) &&
        (item.location.isEmpty || _volume(item.location) == volume) &&
        (previous == null ||
            (!item.dsmUpgrade &&
                comparePackageVersion(item.version, previous!) == true));
  }
}

extension PackageInstallControl on PackageCubit {
  List<String> get knownVolumes => (state.list?.items ?? const <NasPackage>[])
      .map((item) => _volume(item.location))
      .whereType<String>()
      .toSet()
      .toList()
    ..sort();

  bool canInstall(CatalogEntry entry) =>
      !isClosed &&
      !state.busy &&
      state.error == null &&
      state.list?.complete == true &&
      state.catalog?.complete == true &&
      !state._pending.containsKey(entry.id) &&
      knownVolumes.isNotEmpty &&
      entry.version.isNotEmpty &&
      _sameEntry(state.catalog!.find(entry.id), entry) &&
      state.list!.find(entry.id) == null &&
      entry.source != CatalogSource.unknown &&
      enabledInstalls.contains(PackageInstallAction.install);

  bool canUpgrade(NasPackage item) =>
      !isClosed &&
      !state.busy &&
      state.error == null &&
      state.list?.complete == true &&
      !state._pending.containsKey(item.id) &&
      _stable(item) &&
      _volume(item.location) != null &&
      (item.offeredVersion.isEmpty
          ? state.catalog?.complete == true && state.versionFor(item).isNotEmpty
          : comparePackageVersion(item.offeredVersion, item.version) == true) &&
      item.dsmUpgrade &&
      state.evidence(item) == UpdateEvidence.confirmed &&
      identical(state.list?.find(item.id), item) &&
      enabledInstalls.contains(PackageInstallAction.upgrade);

  Future<PackageInstallResult> installPackage(
    CatalogEntry entry, {
    required String volumePath,
  }) =>
      _runInstall(
        action: PackageInstallAction.install,
        id: entry.id,
        name: entry.name,
        volumePath: volumePath.trim(),
        entry: entry,
      );

  Future<PackageInstallResult> upgradePackage(NasPackage item) {
    return _runInstall(
      action: PackageInstallAction.upgrade,
      id: item.id,
      name: item.name,
      volumePath: _volume(item.location),
      item: item,
    );
  }

  Future<PackageInstallResult> _runInstall({
    required PackageInstallAction action,
    required String id,
    required String name,
    String? volumePath,
    CatalogEntry? entry,
    NasPackage? item,
  }) async {
    final upgrade = action == PackageInstallAction.upgrade;
    if (isClosed) return PackageInstallResult.changed;
    if (upgrade ? !canUpgrade(item!) : !canInstall(entry!)) {
      return PackageInstallResult.changed;
    }
    if (volumePath == null ||
        !installVolumePattern.hasMatch(volumePath) ||
        !knownVolumes.contains(volumePath)) {
      return PackageInstallResult.rejected;
    }
    final target = PackageInstallTarget._(
        id,
        item?.sourceId ?? entry!.sourceId,
        upgrade ? state.versionFor(item!) : entry!.version,
        volumePath,
        item?.version);
    final fromCatalog = upgrade && item!.offeredVersion.isEmpty;
    final selectedEntry = fromCatalog ? state.entryFor(item) : entry;
    if (!_guard.acquire()) {
      _emitState(state._installed(list: state.list, notice: '另一个操作正在进行，请稍后再试'));
      return PackageInstallResult.busy;
    }

    final elapsed = Stopwatch()..start();
    Duration remaining() => installBudget - elapsed.elapsed;
    Future<T> within<T>(Future<T> Function() fn) {
      final left = remaining();
      if (left <= Duration.zero) throw TimeoutException('budget');
      return fn().timeout(left);
    }

    _emitState(state._installed(list: state.list, operating: id));
    var submitted = false;
    var verifying = false;
    var result = PackageInstallResult.failed;
    try {
      final cap = await within(_repository.discoverInstallation);
      if (isClosed) return PackageInstallResult.changed;
      if (cap == null) return result = PackageInstallResult.rejected;
      final before = await within(() => _repository.list(discover: true));
      if (isClosed) return PackageInstallResult.changed;
      if (!before.complete) {
        _emitState(state._installed(list: before, operating: id));
        return result = PackageInstallResult.changed;
      }
      if (upgrade) {
        final current = before.find(id);
        if (current == null ||
            current.sourceId != item!.sourceId ||
            current.version != item.version ||
            current.name != item.name ||
            current.location != item.location ||
            current.offeredVersion != item.offeredVersion ||
            !_stable(current) ||
            !current.dsmUpgrade) {
          _emitState(state._installed(list: before, operating: id));
          return result = PackageInstallResult.changed;
        }
      } else if (before.find(id) != null ||
          !before.items.any((p) => _volume(p.location) == volumePath)) {
        _emitState(state._installed(list: before, operating: id));
        return result = PackageInstallResult.changed;
      }

      if (selectedEntry != null) {
        final fresh = await within(_repository.readCatalog);
        if (isClosed) return PackageInstallResult.changed;
        if (fresh?.complete != true ||
            !_sameEntry(fresh!.find(id), selectedEntry)) {
          _emitState(state._directory(snapshot: fresh));
          return result = PackageInstallResult.changed;
        }
      }
      submitted = true;
      final taskId = await within(() => upgrade
          ? _repository.startUpgrade(
              cap: cap,
              id: id,
              volumePath: volumePath,
            )
          : _repository.startInstall(
              cap: cap,
              id: id,
              volumePath: volumePath,
              isOfficial: entry!.source == CatalogSource.official,
            ));

      verifying = true;
      for (var poll = 0; poll < 20; poll++) {
        if (poll > 0) {
          await within(() => Future<void>.delayed(interval));
        }
        if (isClosed) return PackageInstallResult.pending;
        final status = await within(
            () => _repository.installationStatus(cap: cap, taskId: taskId));
        if (isClosed) return PackageInstallResult.pending;
        if (status.blocker != null) {
          return result = _mapBlocker(status.blocker!);
        }
        if (status.finished && !status.installing) {
          if (status.success == false) {
            return result = PackageInstallResult.failed;
          }
          break;
        }
        if (poll == 19) return result = PackageInstallResult.pending;
      }

      // Mandatory readback: "finished" alone never proves install or upgrade.
      for (var attempt = 0; attempt < 3; attempt++) {
        if (attempt > 0) {
          await within(() => Future<void>.delayed(interval));
        }
        if (isClosed) return PackageInstallResult.pending;
        final after = await within(() => _repository.list(discover: true));
        if (isClosed) return PackageInstallResult.pending;
        if (!after.complete) continue;
        _emitState(state._installed(list: after, operating: id));
        if (target.matches(after)) {
          return result = PackageInstallResult.confirmed;
        }
      }
      return result = PackageInstallResult.pending;
    } on PackageInstallBlockException catch (e) {
      return result = _mapBlocker(e.blocker);
    } catch (e) {
      if (isClosed) return PackageInstallResult.pending;
      if (SynologyErrorHelper.isSessionExpired(e)) {
        result = verifying
            ? PackageInstallResult.pending
            : PackageInstallResult.expired;
        _expired();
        return result;
      }
      if (verifying) return result = PackageInstallResult.pending;
      if (SynologyErrorHelper.isPermissionDenied(e)) {
        return result = PackageInstallResult.denied;
      }
      if (const {101, 102, 103, 104}
          .contains(SynologyErrorHelper.parseErrorCode(e))) {
        return result = PackageInstallResult.rejected;
      }
      return result = submitted
          ? PackageInstallResult.pending
          : PackageInstallResult.failed;
    } finally {
      _guard.release();
      if (!isClosed) {
        if (submitted && const {'ContainerManager', 'Docker'}.contains(id)) {
          onChanged?.call(id);
        }
        final message = _installResultMessage(result, upgrade: upgrade);
        final ok = result == PackageInstallResult.confirmed;
        final expired = result == PackageInstallResult.expired;
        // Keep installed-list error null unless the whole session expired,
        // so one blocked install/upgrade does not lock unrelated packages.
        _emitState(state._installed(
          list: state.list,
          pending: result == PackageInstallResult.pending
              ? Map.unmodifiable({...state._pending, id: target})
              : null,
          notice: expired ? null : message,
          error: expired ? message : null,
        ));
        _history.insert(
          0,
          PackageRecord(name, action.name, message, DateTime.now(), ok),
        );
        if (_history.length > 40) _history.removeLast();
        _save();
      }
    }
  }
}
