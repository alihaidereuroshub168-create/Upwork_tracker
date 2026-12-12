import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_routes.dart';
import '../../models/tracker_project.dart';
import '../../providers/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/ui_kit.dart';

/// Admin project list. Employees pick from these projects when they start a
/// tracker. Inactive projects stay in history but disappear from the picker.
class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  final _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _readableError(Object error) {
    final text = error.toString();
    final colon = text.indexOf(': ');
    return colon >= 0 ? text.substring(colon + 2) : text;
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(supabaseServiceProvider).addProject(name);
      ref.invalidate(projectsProvider);
      _name.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Project "$name" added')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_readableError(error))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggle(TrackerProject project) async {
    try {
      await ref.read(supabaseServiceProvider).setProjectActive(
            project.id,
            !project.isActive,
          );
      ref.invalidate(projectsProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_readableError(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsProvider);

    return Scaffold(
      appBar: adminAppBar(
        context,
        title: 'Projects',
        bell: false,
      ),
      drawer: const AppDrawer(currentRoute: AppRoutes.projects),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Add a project',
                    style: AppText.label,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _name,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            hintText: 'Project name',
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 13),
                          ),
                          onSubmitted: (_) => _saving ? null : _add(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 82,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _saving ? null : _add,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          child: Text(_saving ? 'Adding…' : 'Add'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
              child: Text(
                'Projects (${projectsAsync.value?.length ?? 0})',
                style: AppText.sectionTitle,
              ),
            ),
            Expanded(
              child: projectsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(
                  child: Text(
                    'Could not load projects.\n$error',
                    textAlign: TextAlign.center,
                  ),
                ),
                data: (projects) {
                  if (projects.isEmpty) {
                    return const Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        'No projects yet. Add the first one above.',
                        style: AppText.small,
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: projects.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final project = projects[index];
                      return Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.line),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        child: SwitchListTile(
                          title: Text(
                            project.name,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          subtitle: Text(
                            project.isActive
                                ? 'Active — employees can select it'
                                : 'Inactive — hidden from employees',
                            style: AppText.small,
                          ),
                          value: project.isActive,
                          activeThumbColor: AppColors.teal,
                          onChanged: (_) => _toggle(project),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
