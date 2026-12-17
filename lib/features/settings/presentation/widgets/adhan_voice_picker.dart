import 'dart:async';

import 'package:flutter/material.dart';
import 'package:islamic_app/core/services/adhan_voice.dart';
import 'package:just_audio/just_audio.dart';

class AdhanVoicePicker extends StatefulWidget {
  const AdhanVoicePicker({super.key, required this.selected});

  final AdhanVoice selected;

  @override
  State<AdhanVoicePicker> createState() => _AdhanVoicePickerState();
}

class _AdhanVoicePickerState extends State<AdhanVoicePicker> {
  AudioPlayer? _player;
  AdhanVoice? _preview;
  int _previewRevision = 0;
  String? _previewError;

  Future<void> _togglePreview(AdhanVoice voice) async {
    final revision = ++_previewRevision;
    final stopOnly = _preview == voice;
    final player = _player ??= AudioPlayer();
    setState(() {
      _previewError = null;
      _preview = stopOnly ? null : voice;
    });

    try {
      await player.stop();
      if (!mounted || revision != _previewRevision || stopOnly) return;
      await player.setAsset(voice.asset);
      if (!mounted || revision != _previewRevision) return;
      await player.play();
    } catch (_) {
      if (mounted && revision == _previewRevision) {
        setState(() => _previewError = 'تعذّر تشغيل المعاينة. حاول مرة أخرى.');
      }
    } finally {
      if (mounted && revision == _previewRevision) {
        setState(() => _preview = null);
      }
    }
  }

  @override
  void dispose() {
    final player = _player;
    if (player != null) unawaited(player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          children: [
            Text('صوت الأذان', style: theme.textTheme.titleLarge),
            for (final voice in AdhanVoice.values)
              Card(
                margin: const EdgeInsets.only(top: 12),
                color: isDark
                    ? const Color(0xFF282C32)
                    : const Color(0xFFFFFCF7),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: isDark
                        ? const Color(0xFF383E46)
                        : const Color(0xFFEADBCE),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(voice.label, style: theme.textTheme.titleMedium),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _togglePreview(voice),
                            icon: Icon(
                              _preview == voice
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                            label: Text(
                              _preview == voice ? 'إيقاف المعاينة' : 'معاينة',
                            ),
                          ),
                          FilledButton(
                            onPressed: voice == widget.selected
                                ? null
                                : () => Navigator.pop(context, voice),
                            child: Text(
                              voice == widget.selected
                                  ? 'مختار'
                                  : 'اختيار الصوت',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (_previewError case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  message,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
