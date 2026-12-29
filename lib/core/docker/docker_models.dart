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

class DockerContainer {
  const DockerContainer(
      {required this.id,
      required this.name,
      required this.status,
      this.image = '',
      this.health = '',
      this.exitCode,
      this.conflict = false});
  final String id, name, image, status, health;
  final int? exitCode;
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

class DockerState {
  const DockerState(
      {this.interval = 5,
      this.service = DockerService.unknown,
      this.packageId,
      this.volume,
      this.containersStatus = DockerStatus.idle,
      this.projectsStatus = DockerStatus.idle,
      this.resourcesStatus = DockerStatus.idle,
      this.containers = const [],
      this.projects = const [],
      this.resources = const {},
      this.complete = false,
      this.cpuHistory = const [],
      this.memoryHistory = const [],
      this.lastUpdated});
  final int interval;
  final DockerService service;
  final String? packageId, volume;
  final DockerStatus containersStatus, projectsStatus, resourcesStatus;
  final List<DockerContainer> containers;
  final List<DockerProject> projects;
  final Map<String, DockerResource> resources;
  final bool complete;
  final List<double> cpuHistory, memoryHistory;
  final DateTime? lastUpdated;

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
