// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/responsive.dart';
import '../../domain/models.dart';
import '../../domain/validation.dart';
import '../../state/providers.dart';

class DestinationEditScreen extends ConsumerStatefulWidget {
  const DestinationEditScreen({super.key, this.existing});

  final Destination? existing;

  @override
  ConsumerState<DestinationEditScreen> createState() => _DestinationEditScreenState();
}

class _DestinationEditScreenState extends ConsumerState<DestinationEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _serverController;
  late final TextEditingController _keyController;
  late DestinationPreset _preset;
  bool _obscureKey = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final d = widget.existing;
    _nameController = TextEditingController(text: d?.name ?? '');
    _serverController = TextEditingController(text: d?.serverUrl ?? '');
    _keyController = TextEditingController(text: d?.streamKey ?? '');
    _preset = d?.preset ?? DestinationPreset.custom;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _serverController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  void _applyPreset(DestinationPreset preset) {
    final info = PresetInfo.all.firstWhere((p) => p.preset == preset);
    setState(() {
      _preset = preset;
      if (preset != DestinationPreset.custom && info.serverUrl.isNotEmpty) {
        _serverController.text = info.serverUrl;
        if (_nameController.text.trim().isEmpty) {
          _nameController.text = info.label;
        }
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final existing = widget.existing;
    final destination = Destination(
      id: existing?.id ?? 'dest_${DateTime.now().microsecondsSinceEpoch}',
      name: _nameController.text.trim(),
      serverUrl: _serverController.text.trim(),
      streamKey: _keyController.text.trim(),
      preset: _preset,
      position: existing?.position ?? 999,
    );
    final controller = ref.read(destinationControllerProvider.notifier);
    if (existing == null) {
      await controller.add(destination);
    } else {
      await controller.updateDestination(destination);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final info = PresetInfo.all.firstWhere((p) => p.preset == _preset);
    return Scaffold(
      appBar: AppBar(title: Text(existing == null ? 'Add destination' : 'Edit destination')),
      body: ContentWidth(
        maxWidth: kFormMaxWidth,
        child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text('Platform preset', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PresetInfo.all
                  .map(
                    (p) => ChoiceChip(
                      label: Text(p.label),
                      selected: _preset == p.preset,
                      onSelected: (_) => _applyPreset(p.preset),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 6),
            Text(info.help, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 18),
            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. YouTube main channel',
              ),
              validator: (value) => validateDestinationName(value ?? '').error,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _serverController,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Server URL',
                hintText: 'rtmp:// or rtmps:// ingest URL',
              ),
              validator: (value) => validateServerUrl(value ?? '').error,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _keyController,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {}),
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: 'Stream key',
                hintText: info.keyHint,
                helperText: 'Stored encrypted on this device. Never shown in logs.',
                suffixIcon: IconButton(
                  tooltip: _obscureKey ? 'Show stream key' : 'Hide stream key',
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  icon: Icon(_obscureKey ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                ),
              ),
              validator: (value) => validateStreamKey(value ?? '').error,
            ),
            const SizedBox(height: 18),
            if (_serverController.text.trim().isNotEmpty && _keyController.text.trim().isNotEmpty)
              Builder(
                builder: (context) {
                  final urlCheck = validateServerUrl(_serverController.text);
                  final keyCheck = validateStreamKey(_keyController.text);
                  if (!urlCheck.isValid || !keyCheck.isValid) return const SizedBox.shrink();
                  return Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('RTMP endpoint', style: Theme.of(context).textTheme.labelMedium),
                        const SizedBox(height: 4),
                        Text(
                          buildEndpoint(_serverController.text, _keyController.text),
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                      ],
                    ),
                  );
                },
              ),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(existing == null ? 'Add destination' : 'Save changes'),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
