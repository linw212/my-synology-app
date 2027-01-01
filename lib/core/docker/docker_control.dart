part of 'docker_cubit.dart';

// Enable independently only on builds qualified against an isolated container.
const _verifiedActions = {
  if (bool.fromEnvironment('DSM_CONTAINER_START')) DockerAction.start,
  if (bool.fromEnvironment('DSM_CONTAINER_STOP')) DockerAction.stop,
  if (bool.fromEnvironment('DSM_CONTAINER_RESTART')) DockerAction.restart,
  if (bool.fromEnvironment('DSM_CONTAINER_DELETE')) DockerAction.delete,
};

const _verifiedProjectActions = {
  if (bool.fromEnvironment('DSM_PROJECT_START')) DockerProjectAction.start,
  if (bool.fromEnvironment('DSM_PROJECT_STOP')) DockerProjectAction.stop,
};

typedef _Pending = ({DockerContainer before, DockerAction action});
typedef _PendingProject = ({DockerProject before, DockerProjectAction action});

DockerContainer? _match(List<DockerContainer> items, DockerContainer target) {
  final match = items
      .where((e) => e.id == target.id || e.name == target.name)
      .singleOrNull;
  if (match == null ||
      match.conflict ||
      match.id != target.id ||
      match.name != target.name ||
      !match.noComposeLabels ||
      match.isPackage != false) {
    return null;
  }
  return match;
}

bool _confirmed(DockerList list, _Pending operation) {
  if (!list.complete) return false;
  if (operation.action == DockerAction.delete) {
    return list.items.every((e) => !e.conflict && e.id != operation.before.id);
  }
  final current = _match(list.items, operation.before);
  if (current == null) return false;
  return switch (operation.action) {
    DockerAction.start => current.status == 'running',
    DockerAction.stop => const {'exited', 'stopped'}.contains(current.status),
    DockerAction.restart => current.status == 'running' &&
        current.startedAt?.isAfter(operation.before.startedAt!) == true,
    DockerAction.delete => false,
  };
}

DockerProject? _matchProject(List<DockerProject> items, DockerProject target) {
  final match = items.where((e) => e.id == target.id).singleOrNull;
  if (match == null || match.name != target.name) return null;
  return match;
}

bool _projectConfirmed(List<DockerProject> items, _PendingProject operation) {
  final current = _matchProject(items, operation.before);
  if (current == null) return false;
  return switch (operation.action) {
    DockerProjectAction.start => current.status.toUpperCase() == 'RUNNING',
    DockerProjectAction.stop => current.status.toUpperCase() == 'STOPPED',
  };
}

extension DockerControl on DockerCubit {
  bool pending(String id) => _pending.containsKey(id);
  bool get controlling => _controlling;
  bool get controlDenied => _denied;

  void _reconcile(DockerList list) {
    _pending.removeWhere((_, operation) => _confirmed(list, operation));
  }

  Set<DockerAction> actions(DockerContainer item) {
    if (isClosed ||
        _denied ||
        _controlling ||
        pending(item.id) ||
        state.service != DockerService.running ||
        state.containersStatus != DockerStatus.ready ||
        !state.complete ||
        state.projectsStatus != DockerStatus.ready) {
      return {};
    }
    return _eligible(item, state.containers, state.projects);
  }

  Set<DockerAction> _eligible(DockerContainer item, List<DockerContainer> items,
      List<DockerProject> projects) {
    final current = _match(items, item);
    if (current == null ||
        current.status != item.status ||
        current.startedAt != item.startedAt ||
        current.image != item.image ||
        projects.any((p) => p.containerIds.contains(item.id)) ||
        !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]*$').hasMatch(item.name)) {
      return {};
    }
    return <DockerAction>{
      if (current.group == DockerGroup.stopped) ...[
        DockerAction.start,
        DockerAction.delete,
      ],
      if (current.status == 'running') ...[
        DockerAction.stop,
        if (current.startedAt != null && current.startedAt!.year > 1)
          DockerAction.restart,
      ]
    }.intersection(enabled);
  }

  Future<ControlResult> control(
      DockerContainer item, DockerAction action) async {
    if (_controlling) return ControlResult.busy;
    if (pending(item.id)) return ControlResult.pending;
    if (!actions(item).contains(action)) return ControlResult.changed;
    if (!guard.acquire()) return ControlResult.busy;
    _controlling = true;
    _stop();
    final id = _generation;
    final operation = (before: item, action: action);
    var submitted = false;
    var accepted = false;
    final elapsed = Stopwatch()..start();
    Duration remaining() => controlBudget - elapsed.elapsed;
    Future<T> within<T>(Future<T> Function() request) {
      final left = remaining();
      if (left <= Duration.zero) throw TimeoutException('budget');
      return request().timeout(left);
    }

    _notifyControl();
    try {
      final discovery = await within(_repo.discover);
      if (!_active(id) ||
          discovery.service != DockerService.running ||
          discovery.packageId != state.packageId) {
        return ControlResult.changed;
      }
      final projects = await within(_repo.projects);
      if (!_active(id)) return ControlResult.changed;
      final list = await within(_repo.containers);
      if (!_active(id) ||
          !list.complete ||
          !_eligible(item, list.items, projects).contains(action)) {
        return ControlResult.changed;
      }
      await within(() {
        _pending[item.id] = operation;
        submitted = true;
        return _repo.submit(item, action);
      });
      accepted = true;
      for (var attempt = 0; attempt < 4; attempt++) {
        if (attempt > 0) {
          await within(
              () => Future<void>.delayed(verifyDelay * (1 << (attempt - 1))));
        }
        if (!_active(id)) break;
        final after = await within(_repo.containers);
        if (!_active(id)) break;
        if (_confirmed(after, operation)) {
          _pending.remove(item.id);
          return ControlResult.confirmed;
        }
      }
      return ControlResult.pending;
    } catch (e) {
      if (_active(id)) {
        if (_expiredSession(e)) return ControlResult.expired;
        if (submitted &&
            !accepted &&
            const {101, 102, 103, 104}
                .contains(SynologyErrorHelper.parseErrorCode(e))) {
          _pending.remove(item.id);
          return ControlResult.rejected;
        }
        if (SynologyErrorHelper.isPermissionDenied(e)) {
          _denied = true;
          if (!accepted) _pending.remove(item.id);
          return accepted ? ControlResult.pending : ControlResult.denied;
        }
      }
      return submitted ? ControlResult.pending : ControlResult.failed;
    } finally {
      _controlling = false;
      guard.release();
      if (_active(id) ||
          (!isClosed &&
              _visible &&
              state.containersStatus != DockerStatus.expired)) {
        // Refresh owns its own generation and cannot send a write.
        final updated = refresh();
        final left = remaining();
        if (left > Duration.zero) await updated.timeout(left, onTimeout: () {});
      }
    }
  }

  bool projectPending(String id) => _pendingProjects.containsKey(id);
  bool get projectControlDenied => _projectDenied;

  void _reconcileProjects(List<DockerProject> items) {
    _pendingProjects
        .removeWhere((_, operation) => _projectConfirmed(items, operation));
  }

  Set<DockerProjectAction> _eligibleProject(
      DockerProject project, List<DockerProject> items) {
    final current = _matchProject(items, project);
    if (current == null ||
        current.status != project.status ||
        !setEquals(
            current.containerIds.toSet(), project.containerIds.toSet())) {
      return {};
    }
    return switch (current.status.toUpperCase()) {
      'STOPPED' || 'CREATED' => {DockerProjectAction.start},
      'RUNNING' => {DockerProjectAction.stop},
      _ => <DockerProjectAction>{},
    }
        .intersection(enabledProjectActions);
  }

  Set<DockerProjectAction> projectActions(DockerProject project) {
    if (isClosed ||
        _projectDenied ||
        _controlling ||
        projectPending(project.id) ||
        state.service != DockerService.running ||
        state.projectsStatus != DockerStatus.ready) {
      return {};
    }
    return _eligibleProject(project, state.projects);
  }

  Future<ControlResult> controlProject(
      DockerProject project, DockerProjectAction action) async {
    if (_controlling) return ControlResult.busy;
    if (projectPending(project.id)) return ControlResult.pending;
    if (!projectActions(project).contains(action)) return ControlResult.changed;
    if (!guard.acquire()) return ControlResult.busy;
    _controlling = true;
    _stop();
    final id = _generation;
    final operation = (before: project, action: action);
    var submitted = false;
    var accepted = false;
    final elapsed = Stopwatch()..start();
    Duration remaining() => controlBudget - elapsed.elapsed;
    Future<T> within<T>(Future<T> Function() request) {
      final left = remaining();
      if (left <= Duration.zero) throw TimeoutException('budget');
      return request().timeout(left);
    }

    _notifyControl();
    try {
      final discovery = await within(_repo.discover);
      if (!_active(id) ||
          discovery.service != DockerService.running ||
          discovery.packageId != state.packageId) {
        return ControlResult.changed;
      }
      final projects = await within(_repo.projects);
      if (!_active(id) ||
          !_eligibleProject(project, projects).contains(action)) {
        return ControlResult.changed;
      }
      await within(() {
        _pendingProjects[project.id] = operation;
        submitted = true;
        return _repo.submitProject(project, action);
      });
      accepted = true;
      for (var attempt = 0; attempt < 4; attempt++) {
        if (attempt > 0) {
          await within(
              () => Future<void>.delayed(verifyDelay * (1 << (attempt - 1))));
        }
        if (!_active(id)) break;
        final after = await within(_repo.projects);
        if (!_active(id)) break;
        if (_projectConfirmed(after, operation)) {
          _pendingProjects.remove(project.id);
          return ControlResult.confirmed;
        }
      }
      return ControlResult.pending;
    } catch (e) {
      if (_active(id)) {
        if (_expiredSession(e)) return ControlResult.expired;
        if (submitted &&
            !accepted &&
            const {101, 102, 103, 104}
                .contains(SynologyErrorHelper.parseErrorCode(e))) {
          _pendingProjects.remove(project.id);
          return ControlResult.rejected;
        }
        if (SynologyErrorHelper.isPermissionDenied(e)) {
          _projectDenied = true;
          if (!accepted) _pendingProjects.remove(project.id);
          return accepted ? ControlResult.pending : ControlResult.denied;
        }
      }
      return submitted ? ControlResult.pending : ControlResult.failed;
    } finally {
      _controlling = false;
      guard.release();
      if (_active(id) ||
          (!isClosed &&
              _visible &&
              state.containersStatus != DockerStatus.expired)) {
        final updated = refresh();
        final left = remaining();
        if (left > Duration.zero) await updated.timeout(left, onTimeout: () {});
      }
    }
  }
}
