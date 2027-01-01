import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../core/docker/docker_cubit.dart';
import '../core/packages/package_cubit.dart';
import 'docker/pages/docker_page.dart';
import 'packages/pages/packages_page.dart';

/// These destinations belong to the authenticated shell, below Navigator.
/// Keep them lazy: browsing the catalog must not start Docker or music.
class ManagementLinks {
  const ManagementLinks(
      {required this.docker,
      required this.packages,
      required this.music,
      this.notes,
      required this.selectTab});
  final DockerCubit Function() docker;
  final PackageCubit Function() packages;
  final VoidCallback music;
  final VoidCallback? notes;
  final ValueChanged<int> selectTab;
}

Widget provideManagement(BuildContext context, Widget child) {
  final links = context.read<ManagementLinks?>();
  if (links == null) return child;
  if (ModalRoute.of(context)?.settings.name == '/docker') {
    child = BlocProvider.value(value: links.docker(), child: child);
  }
  return RepositoryProvider.value(value: links, child: child);
}

void openNotes(BuildContext context) =>
    context.read<ManagementLinks?>()?.notes?.call();

bool canOpenPackage(BuildContext context, String id) {
  final links = context.read<ManagementLinks?>();
  if (id == 'NoteStation') return links?.notes != null;
  return links != null &&
      const {
        'ContainerManager',
        'Docker',
        'AudioStation',
        'DownloadStation',
        'SynologyPhotos',
        'FileStation'
      }.contains(id);
}

void openPackageApp(BuildContext context, String id) {
  final links = context.read<ManagementLinks?>();
  if (links == null) return;
  switch (id) {
    case 'ContainerManager':
    case 'Docker':
      openDocker(context);
    case 'NoteStation':
      links.notes?.call();
    case 'AudioStation':
      links.music();
    case 'FileStation':
      links.selectTab(1);
    case 'SynologyPhotos':
      links.selectTab(2);
    case 'DownloadStation':
      links.selectTab(3);
  }
}

void openDocker(BuildContext context) {
  final links = context.read<ManagementLinks>();
  final fromPackages = ModalRoute.of(context)?.settings.name == '/packages';
  if (fromPackages && context.read<DockerCubit?>() != null) {
    Navigator.pop(context);
    return;
  }
  final cubit = links.docker();
  final packages = links.packages();
  Navigator.push(
      context,
      MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/docker'),
          builder: (ctx) => RepositoryProvider.value(
                value: links,
                child: MultiBlocProvider(
                    providers: [
                      BlocProvider.value(value: cubit),
                      BlocProvider.value(value: packages),
                    ],
                    child: Builder(
                        builder: (routeContext) => DockerPage(onPackages: (id) {
                              if (fromPackages) {
                                Navigator.pop(routeContext);
                              } else {
                                openPackages(routeContext, focusId: id);
                              }
                            }))),
              )));
}
