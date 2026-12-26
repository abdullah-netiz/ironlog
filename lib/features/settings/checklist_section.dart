import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utilities/ids.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/components/feedback.dart';
import '../../shared/widgets/basics.dart';

class ChecklistSection extends ConsumerWidget {
  const ChecklistSection({super.key});

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    ChecklistItem item,
  ) async {
    final yes = await confirm(
      context,
      title: 'Remove "${item.title}"?',
      message:
          'It disappears from today onwards. Days you have already logged keep it.',
      action: 'Remove',
    );
    if (yes && context.mounted) {
      await guard(
        context,
        () => ref
            .read(actionsProvider)
            .saveItem(item.copyWith(archivedOn: ref.read(todayProvider))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(dataProvider).activeItems;
    return SectionCard(
      title: 'Daily checklist',
      subtitle: 'Drag to reorder. Optional tasks never lower your score.',
      trailing: OutlinedButton(
        onPressed: () => showForm(
          context,
          title: 'Add task',
          child: _ItemForm(nextOrder: items.length),
        ),
        child: const Text('Add task'),
      ),
      child: ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        proxyDecorator: (child, _, _) => Material(
          color: context.colors.raised,
          borderRadius: BorderRadius.circular(Radii.control),
          child: child,
        ),
        onReorderItem: (from, to) {
          final ids = [for (final i in items) i.id];
          ids.insert(to, ids.removeAt(from));
          guard(context, () => ref.read(actionsProvider).reorderItems(ids));
        },
        children: [
          for (final (i, item) in items.indexed)
            Padding(
              key: ValueKey(item.id),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  ReorderableDragStartListener(
                    index: i,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          size: 20,
                          color: context.colors.faint,
                          semanticLabel: 'Reorder ${item.title}',
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, style: context.text.bodyLarge),
                        Text(
                          '${WeekdayPicker.describe(item.weekdays)}${item.optional ? ', optional' : ''}',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit ${item.title}',
                    onPressed: () => showForm(
                      context,
                      title: 'Edit task',
                      child: _ItemForm(item: item, nextOrder: 0),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Remove ${item.title}',
                    onPressed: () => _remove(context, ref, item),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ItemForm extends ConsumerStatefulWidget {
  const _ItemForm({this.item, required this.nextOrder});
  final ChecklistItem? item;
  final int nextOrder;

  @override
  ConsumerState<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends ConsumerState<_ItemForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.item?.title ?? '');
  late bool _optional = widget.item?.optional ?? false;
  late Set<int> _days = widget.item?.weekdays ?? ChecklistItem.allWeekdays;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _days.isEmpty) return;
    final title = _title.text.trim();
    final item =
        widget.item?.copyWith(
          title: title,
          optional: _optional,
          weekdays: _days,
        ) ??
        ChecklistItem(
          id: newId(),
          title: title,
          kind: ChecklistKind.custom,
          optional: _optional,
          weekdays: _days,
          activeFrom: ref.read(todayProvider),
          sortOrder: widget.nextOrder,
        );
    final ok = await guard(
      context,
      () => ref.read(actionsProvider).saveItem(item),
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _title,
          autofocus: widget.item == null,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Task',
            hintText: 'Slept 8 hours',
          ),
          validator: (v) =>
              (v ?? '').trim().isEmpty ? 'Describe the task' : null,
          onFieldSubmitted: (_) => _save(),
        ),
        const SizedBox(height: Insets.s),
        Text('Days', style: context.text.labelLarge),
        const SizedBox(height: 8),
        WeekdayPicker(
          selected: _days,
          onChanged: (d) => setState(() => _days = d),
        ),
        if (_days.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Choose at least one day',
              style: context.text.bodySmall!.copyWith(
                color: context.colors.danger,
              ),
            ),
          ),
        const SizedBox(height: Insets.m),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Optional', style: context.text.bodyLarge),
          subtitle: Text(
            'Leaving it undone does not lower your score',
            style: context.text.bodySmall,
          ),
          value: _optional,
          onChanged: (v) => setState(() => _optional = v),
        ),
        if (widget.item != null)
          Text(
            'Changes to days and optional apply to past days too.',
            style: context.text.bodySmall,
          ),
        const SizedBox(height: Insets.l),
        FilledButton(onPressed: _save, child: const Text('Save task')),
      ],
    ),
  );
}
