import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../models/records.dart';
import '../../providers/app_data.dart';
import '../../shared/widgets/basics.dart';

enum _SaveState { idle, pending, saved, failed }

/// The journal for one day. Saves itself shortly after typing stops, and
/// immediately when the editor closes, the app is hidden or the window shuts.
///
/// Give it a key containing the day, so each day gets its own editor.
class JournalEditor extends ConsumerStatefulWidget {
  const JournalEditor({super.key, required this.day, required this.journal});
  final DateTime day;
  final Journal journal;

  @override
  ConsumerState<JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends ConsumerState<JournalEditor> {
  static const _delay = Duration(milliseconds: 600);

  final _fields = {
    for (final k in [
      'meals', 'workout', 'strength', 'problems', 'observations', 'notes', //
    ])
      k: TextEditingController(),
  };
  int? _energy;
  int? _appetite;

  late final AppActions _actions = ref.read(actionsProvider);
  late final AppLifecycleListener _lifecycle;
  Timer? _debounce;
  bool _dirty = false;
  Future<void> _queue = Future.value();
  _SaveState _state = _SaveState.idle;

  /// Everything this editor has written, so its own saves coming back from the
  /// database are not mistaken for outside changes such as a restored backup.
  final _written = <String>{};

  @override
  void initState() {
    super.initState();
    _actions;
    _load(widget.journal);
    _lifecycle = AppLifecycleListener(
      onHide: _flush,
      onInactive: _flush,
      onExitRequested: () async {
        await _flush();
        return AppExitResponse.exit;
      },
    );
  }

  void _load(Journal j) {
    _fields['meals']!.text = j.meals;
    _fields['workout']!.text = j.workout;
    _fields['strength']!.text = j.strength;
    _fields['problems']!.text = j.problems;
    _fields['observations']!.text = j.observations;
    _fields['notes']!.text = j.notes;
    _energy = j.energy;
    _appetite = j.appetite;
  }

  Journal get _current => Journal(
    meals: _fields['meals']!.text,
    workout: _fields['workout']!.text,
    strength: _fields['strength']!.text,
    problems: _fields['problems']!.text,
    observations: _fields['observations']!.text,
    notes: _fields['notes']!.text,
    energy: _energy,
    appetite: _appetite,
  );

  String _signature(Journal j) => j.toRow(widget.day).values.join('\u0000');

  @override
  void didUpdateWidget(JournalEditor old) {
    super.didUpdateWidget(old);
    final incoming = _signature(widget.journal);
    if (!_dirty &&
        incoming != _signature(old.journal) &&
        !_written.contains(incoming)) {
      _load(widget.journal);
    }
  }

  void _changed() {
    _dirty = true;
    if (_state != _SaveState.pending) {
      setState(() => _state = _SaveState.pending);
    }
    _debounce?.cancel();
    _debounce = Timer(_delay, _flush);
  }

  /// Saves run one after another so an older one can never land last.
  Future<void> _flush() {
    _debounce?.cancel();
    if (!_dirty) return _queue;
    _dirty = false;
    final journal = _current;
    _written.add(_signature(journal));
    return _queue = _queue.then((_) async {
      try {
        await _actions.saveJournal(widget.day, journal);
        if (mounted && !_dirty) setState(() => _state = _SaveState.saved);
      } catch (e) {
        debugPrint('Journal save failed: $e');
        _dirty = true;
        if (mounted) setState(() => _state = _SaveState.failed);
      }
    });
  }

  @override
  void dispose() {
    _flush();
    _debounce?.cancel();
    _lifecycle.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(String key, String label, String hint, {int lines = 2}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: Insets.m),
        child: TextField(
          controller: _fields[key],
          onChanged: (_) => _changed(),
          minLines: lines,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            alignLabelWithHint: true,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Journal',
    trailing: _SaveIndicator(state: _state, onRetry: _flush),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field('notes', 'Notes', 'Anything about today', lines: 6),
        AutoGrid(
          minWidth: 220,
          maxColumns: 2,
          children: [
            _Rating(
              label: 'Energy',
              value: _energy,
              onChanged: (v) {
                setState(() => _energy = v);
                _changed();
              },
            ),
            _Rating(
              label: 'Appetite',
              value: _appetite,
              onChanged: (v) {
                setState(() => _appetite = v);
                _changed();
              },
            ),
          ],
        ),
        const SizedBox(height: Insets.l),
        _field('meals', 'Meals and food', 'What you ate and when'),
        _field('workout', 'Workout', 'How the session went'),
        _field(
          'strength',
          'Exercises and strength',
          'Lifts that went up, stalled or felt off',
        ),
        _field('problems', 'Problems', 'Missed meals, soreness, poor sleep'),
        _field('observations', 'Observations', 'Patterns worth remembering'),
      ],
    ),
  );
}

class _SaveIndicator extends StatelessWidget {
  const _SaveIndicator({required this.state, required this.onRetry});
  final _SaveState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (state == _SaveState.failed) {
      return TextButton.icon(
        onPressed: onRetry,
        icon: Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
        label: const Text('Not saved. Try again'),
      );
    }
    final (icon, text) = switch (state) {
      _SaveState.pending => (Icons.more_horiz_rounded, 'Saving'),
      _SaveState.saved => (Icons.check_rounded, 'Saved'),
      _ => (Icons.edit_note_rounded, 'Saves as you type'),
    };
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: state == _SaveState.saved ? c.accent : c.faint,
          ),
          const SizedBox(width: 5),
          Text(text, style: context.text.bodySmall),
        ],
      ),
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;

  static const _words = ['Very low', 'Low', 'Okay', 'Good', 'Very good'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: context.text.labelLarge),
            const SizedBox(width: 8),
            Text(
              value == null ? 'Not rated' : _words[value! - 1],
              style: context.text.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 1; i <= 5; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == 5 ? 0 : 4),
                  child: Semantics(
                    button: true,
                    selected: value == i,
                    label: '$label: ${_words[i - 1]}',
                    excludeSemantics: true,
                    child: Material(
                      color: value != null && i <= value! ? c.accent : c.raised,
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        // Tapping the current rating clears it.
                        onTap: () => onChanged(value == i ? null : i),
                        child: SizedBox(
                          height: 40,
                          child: Center(
                            child: Text(
                              '$i',
                              style: context.text.labelLarge!.copyWith(
                                color: value != null && i <= value!
                                    ? c.onAccent
                                    : c.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
