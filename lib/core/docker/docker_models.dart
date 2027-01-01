import 'dart:collection';

enum DockerStatus {
  idle,
  loading,
  ready,
  stale,
  denied,
  unsupported,
  expired,
  failed
}

enum DockerService { running, stopped, missing, unknown }

enum DockerGroup { running, stopped, abnormal, other }

enum DockerAction { start, stop, restart, delete }

enum DockerProjectAction { start, stop }

class DockerPortBinding {
  const DockerPortBinding({
    required this.containerPort,
    this.protocol = 'tcp',
    this.hostPort = '',
    this.hostIp = '',
  });
  final String containerPort, protocol, hostPort, hostIp;
}

class DockerMountSummary {
  const DockerMountSummary({
    required this.type,
    required this.destination,
    required this.readOnly,
  });
  final String type, destination;
  final bool readOnly;
}

class DockerContainerDetail {
  const DockerContainerDetail({
    this.ports = const [],
    this.mounts = const [],
    this.networkMode = '',
    this.networks = const [],
    this.restartPolicy = '',
  });
  final List<DockerPortBinding> ports;
  final List<DockerMountSummary> mounts;
  final String networkMode, restartPolicy;
  final List<String> networks;
}

enum ControlResult {
  rejected,
  confirmed,
  pending,
  busy,
  changed,
  denied,
  failed,
  expired
}

class DockerContainer {
  const DockerContainer(
      {required this.id,
      required this.name,
      required this.status,
      this.image = '',
      this.health = '',
      this.exitCode,
      this.isPackage,
      this.noComposeLabels = false,
      this.startedAt,
      this.conflict = false});
  final String id, name, image, status, health;
  final int? exitCode;
  final bool? isPackage;
  final bool noComposeLabels;
  final DateTime? startedAt;
  final bool conflict;
  DockerGroup get group {
    if (conflict) return DockerGroup.other;
    if (health == 'unhealthy' || status == 'dead') return DockerGroup.abnormal;
    return switch (status) {
      'running' => DockerGroup.running,
      'stopped' || 'exited' => DockerGroup.stopped,
      _ => DockerGroup.other
    };
  }
}

class DockerProject {
  const DockerProject(
      {required this.id,
      required this.name,
      required this.status,
      this.containerIds = const []});
  final String id, name, status;
  final List<String> containerIds;
}

class DockerResource {
  const DockerResource({this.name = '', this.cpu, this.memory});
  final String name;
  final double? cpu;
  final int? memory;
}

// Resource samples retain this list, so they also retain its Compose index.
class _Containers extends UnmodifiableListView<DockerContainer> {
  _Containers(List<DockerContainer> items)
      : super(items.toList(growable: false));

  late final _byId = _index();

  Map<String, DockerContainer?> _index() {
    final map = <String, DockerContainer?>{};
    for (final item in this) {
      final id = item.id;
      map[id] = item.conflict || map.containsKey(id) ? null : item;
    }
    return map;
  }
}

class DockerState {
  DockerState(
      {this.interval = 5,
      this.service = DockerService.unknown,
      this.packageId,
      this.volume,
      this.containersStatus = DockerStatus.idle,
      this.projectsStatus = DockerStatus.idle,
      this.resourcesStatus = DockerStatus.idle,
      List<DockerContainer> containers = const [],
      this.projects = const [],
      this.resources = const {},
      this.complete = false,
      this.cpuHistory = const [],
      this.memoryHistory = const [],
      this.lastUpdated})
      : _containers =
            containers is _Containers ? containers : _Containers(containers);
  final int interval;
  final DockerService service;
  final String? packageId, volume;
  final DockerStatus containersStatus, projectsStatus, resourcesStatus;
  final _Containers _containers;
  List<DockerContainer> get containers => _containers;
  final List<DockerProject> projects;
  final Map<String, DockerResource> resources;
  final bool complete;
  final List<double> cpuHistory, memoryHistory;
  final DateTime? lastUpdated;

  List<DockerContainer> visibleMembers(DockerProject project) {
    if (containersStatus != DockerStatus.ready &&
        containersStatus != DockerStatus.stale) {
      return const [];
    }
    return [
      for (final id in project.containerIds)
        if (_containers._byId[id] case final DockerContainer c) c,
    ];
  }

  DockerState copyWith(
          {int? interval,
          DockerStatus? containersStatus,
          DockerStatus? projectsStatus,
          DockerStatus? resourcesStatus,
          List<DockerContainer>? containers,
          List<DockerProject>? projects,
          Map<String, DockerResource>? resources,
          bool? complete,
          List<double>? cpuHistory,
          List<double>? memoryHistory,
          DateTime? lastUpdated,
          bool clearTime = false}) =>
      DockerState(
          interval: interval ?? this.interval,
          service: service,
          packageId: packageId,
          volume: volume,
          containersStatus: containersStatus ?? this.containersStatus,
          projectsStatus: projectsStatus ?? this.projectsStatus,
          resourcesStatus: resourcesStatus ?? this.resourcesStatus,
          containers: containers ?? this.containers,
          projects: projects ?? this.projects,
          resources: resources ?? this.resources,
          complete: complete ?? this.complete,
          cpuHistory: cpuHistory ?? this.cpuHistory,
          memoryHistory: memoryHistory ?? this.memoryHistory,
          lastUpdated: clearTime ? null : lastUpdated ?? this.lastUpdated);
}
