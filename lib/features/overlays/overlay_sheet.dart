// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories.dart';
import '../../core/responsive.dart';
import '../../domain/models.dart';
import '../../domain/validation.dart';
import '../../state/providers.dart';

Future<void> showOverlaySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _OverlaySheet(),
  );
}

class _OverlaySheet extends ConsumerStatefulWidget {
  const _OverlaySheet();

  @override
  ConsumerState<_OverlaySheet> createState() => _OverlaySheetState();
}

class _OverlaySheetState extends ConsumerState<_OverlaySheet> {
  Future<void> _addOverlay(String type) async {
    final initial = OverlayItem(
      id: 'ov_${DateTime.now().microsecondsSinceEpoch}',
      type: type,
      text: type == 'text' ? 'Live from Northern Arizona' : '',
      y: type == 'text' ? 8 : 74,
      x: type == 'text' ? 5 : 68,
      width: type == 'image' ? 26 : 55,
      height: type == 'image' ? 16 : 12,
    );
    final result = await showDialog<OverlayItem>(
      context: context,
      builder: (_) => _OverlayEditorDialog(item: initial),
    );
    if (result != null) {
      await ref.read(overlayControllerProvider.notifier).addItem(result);
    }
  }

  Future<void> _editOverlay(OverlayItem item) async {
    final result = await showDialog<OverlayItem>(
      context: context,
      builder: (_) => _OverlayEditorDialog(item: item),
    );
    if (result != null) {
      await ref.read(overlayControllerProvider.notifier).updateItem(result);
    }
  }

  Future<void> _savePreset() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save overlay preset'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Preset name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await ref.read(overlayControllerProvider.notifier).savePreset(name);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved preset "$name"')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(overlayControllerProvider);
    final controller = ref.read(overlayControllerProvider.notifier);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
          maxWidth: kContentMaxWidth,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Row(
              children: [
                Text('Overlays', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                TextButton.icon(
                  onPressed: state.active.isEmpty ? null : _savePreset,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save preset'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Overlays are drawn into the broadcast and the preview. Position and size are percentages of the frame.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.text_fields, size: 18),
                  label: const Text('Text'),
                  onPressed: () => _addOverlay('text'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.image_outlined, size: 18),
                  label: const Text('Image / logo'),
                  onPressed: () => _addOverlay('image'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.schedule, size: 18),
                  label: const Text('Timestamp'),
                  onPressed: () => _addOverlay('timestamp'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (state.active.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text('No overlays on this broadcast yet.',
                    style: Theme.of(context).textTheme.bodyMedium),
              )
            else
              ...state.active.map(
                (item) => Card(
                  margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
                  child: ListTile(
                    leading: Icon(_iconFor(item.type)),
                    title: Text(
                      item.type == 'image'
                          ? (item.imageName ?? 'Image overlay')
                          : item.type == 'timestamp'
                              ? 'Timestamp'
                              : item.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      'x ${item.x.round()}%, y ${item.y.round()}%, '
                      '${item.width.round()}x${item.height.round()}%, '
                      'opacity ${(item.opacity * 100).round()}%',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit overlay',
                          onPressed: () => _editOverlay(item),
                          icon: const Icon(Icons.tune),
                        ),
                        IconButton(
                          tooltip: 'Remove overlay',
                          onPressed: () => controller.removeItem(item.id),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Text('Saved presets', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (state.presets.isEmpty)
              Text('No presets yet. Set up overlays, then tap Save preset.',
                  style: Theme.of(context).textTheme.bodySmall)
            else
              ...state.presets.map(
                (preset) => Card(
                  margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
                  child: ListTile(
                    leading: const Icon(Icons.bookmark_outline),
                    title: Text(preset.name),
                    subtitle: Text('${preset.items.length} overlay(s)'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => controller.applyPreset(preset.id),
                          child: const Text('Apply'),
                        ),
                        IconButton(
                          tooltip: 'Delete preset',
                          onPressed: () => controller.deletePreset(preset.id),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }

  IconData _iconFor(String type) => switch (type) {
        'image' => Icons.image_outlined,
        'timestamp' => Icons.schedule,
        _ => Icons.text_fields,
      };
}

class _OverlayEditorDialog extends StatefulWidget {
  const _OverlayEditorDialog({required this.item});
  final OverlayItem item;

  @override
  State<_OverlayEditorDialog> createState() => _OverlayEditorDialogState();
}

class _OverlayEditorDialogState extends State<_OverlayEditorDialog> {
  late OverlayItem _item;
  late final TextEditingController _textController;
  String? _error;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _textController = TextEditingController(text: _item.text);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      final bytes = await file?.readAsBytes();
      if (file != null && bytes != null) {
        setState(() {
          _item = _item.copyWith(
            imageName: file.name,
            imageBase64: encodeImageBytes(bytes),
          );
        });
      }
    } catch (e) {
      setState(() => _error = 'Could not load that image.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _save() {
    final updated = _item.type == 'text'
        ? _item.copyWith(text: _textController.text.trim())
        : _item;
    final check = validateOverlay(updated);
    if (!check.isValid) {
      setState(() => _error = check.error);
      return;
    }
    Navigator.pop(context, updated);
  }

  @override
  Widget build(BuildContext context) {
    final type = _item.type;
    return AlertDialog(
      title: Text(switch (type) {
        'image' => 'Image overlay',
        'timestamp' => 'Timestamp overlay',
        _ => 'Text overlay',
      }),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (type == 'text')
              TextField(
                controller: _textController,
                decoration: const InputDecoration(labelText: 'Text'),
                maxLength: 80,
              ),
            if (type == 'image') ...[
              Text(_item.imageName ?? 'No image selected'),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _picking ? null : _pickImage,
                icon: const Icon(Icons.upload_file),
                label: Text(_picking ? 'Loading...' : 'Choose image'),
              ),
              const SizedBox(height: 8),
            ],
            if (type == 'timestamp')
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Shows the current date and time, updated every second.'),
              ),
            _slider('Horizontal position', _item.x, 0, 100, (v) {
              setState(() => _item = _item.copyWith(x: v));
            }, '${_item.x.round()}%'),
            _slider('Vertical position', _item.y, 0, 100, (v) {
              setState(() => _item = _item.copyWith(y: v));
            }, '${_item.y.round()}%'),
            _slider('Width', _item.width, 5, 100, (v) {
              setState(() => _item = _item.copyWith(width: v));
            }, '${_item.width.round()}%'),
            _slider('Height', _item.height, 5, 100, (v) {
              setState(() => _item = _item.copyWith(height: v));
            }, '${_item.height.round()}%'),
            _slider('Opacity', _item.opacity, 0.05, 1, (v) {
              setState(() => _item = _item.copyWith(opacity: v));
            }, '${(_item.opacity * 100).round()}%'),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Apply')),
      ],
    );
  }

  Widget _slider(String label, double value, double min, double max,
      ValueChanged<double> onChanged, String display) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const Spacer(),
            Text(display, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
