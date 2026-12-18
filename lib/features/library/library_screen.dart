// Copyright (c) 2026 Online Tech Support LLC. SPDX-License-Identifier: MIT

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/responsive.dart';
import '../../state/providers.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordings = ref.watch(recordingControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Library')),
      body: ContentWidth(
        child: recordings.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.video_library_outlined,
                        size: 52, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 12),
                    Text('No recordings yet',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    const Text(
                      'Turn on "Record while streaming" in Settings and your broadcasts will be saved to the Gallery and listed here.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              itemCount: recordings.length,
              itemBuilder: (context, index) {
                final item = recordings[index];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.movie_creation_outlined,
                          color: Theme.of(context).colorScheme.primary),
                    ),
                    title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${formatDate(item.createdAtMillis)}\n'
                      '${formatDurationMs(item.durationMs)} • ${formatBytes(item.sizeBytes)}'
                      '${item.uri == null ? ' • stored in app storage' : ' • saved in Gallery'}',
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      tooltip: 'Remove from list',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _confirmRemove(context, ref, item.id, item.name),
                    ),
                  ),
                );
              },
            ),
      ),
    );
  }

  Future<void> _confirmRemove(BuildContext context, WidgetRef ref, String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove recording?'),
        content: Text(
          '$name will be removed from this list. The video file in your Gallery is kept.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(recordingControllerProvider.notifier).remove(id);
    }
  }
}
