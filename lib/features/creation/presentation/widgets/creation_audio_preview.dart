import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/storage/authenticated_cache.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../injection.dart';
import '../../../music/data/services/just_audio_player_service_impl.dart';
import '../../../music/presentation/cubit/music_player_cubit.dart';
import '../../../music/presentation/cubit/music_player_state.dart';
import 'creation_screen_widgets.dart';

class CreationAudioPreview extends StatefulWidget {
  const CreationAudioPreview({super.key, required this.path});

  final String path;

  @override
  State<CreationAudioPreview> createState() => _CreationAudioPreviewState();
}

class _CreationAudioPreviewState extends State<CreationAudioPreview> {
  final _player = AudioPlayer(useProxyForRequestHeaders: false);
  late final _audio = JustAudioPlayerServiceImpl(player: _player);
  bool _loaded = false;
  bool _loading = false;
  bool _visible = true;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    if (!_visible && _player.playing) unawaited(_player.pause());
  }

  Future<void> _toggle() async {
    if (_loading) return;
    if (_player.playing &&
        _player.processingState != ProcessingState.completed) {
      await _player.pause();
      return;
    }
    final music = context.read<MusicPlayerCubit>();
    if (!_loaded) {
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        final headers = await AuthenticatedCacheManager.getAuthHeaders(
          sl<SecureStorageService>(),
        );
        if (!mounted) return;
        await _audio.loadUrl(
          AuthenticatedCacheManager.resolveUrl(widget.path),
          headers: headers,
        );
        _loaded = true;
      } catch (_) {
        if (mounted) {
          setState(
            () => _error = 'No se pudo cargar el audio. Inténtalo de nuevo.',
          );
        }
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    }
    if (!mounted || !_visible || !_loaded) return;
    if (music.state.isPlaying || music.state.isBuffering) await music.pause();
    if (!mounted || !_visible) return;
    try {
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      if (mounted && _visible) await _audio.play();
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo reproducir el audio.');
    }
  }

  @override
  void dispose() {
    unawaited(_audio.dispose());
    super.dispose();
  }

  String _clock(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<MusicPlayerCubit, MusicPlayerState>(
      listenWhen: (previous, current) =>
          !previous.isPlaying && current.isPlaying,
      listener: (context, state) {
        if (_player.playing) unawaited(_player.pause());
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (context, snapshot) {
              final current = snapshot.data;
              final playing =
                  (current?.playing ?? false) &&
                  current?.processingState != ProcessingState.completed;
              return OutlinedButton.icon(
                onPressed: _loading ? null : _toggle,
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                label: Text(
                  _loading
                      ? 'Cargando audio…'
                      : playing
                      ? 'Pausar'
                      : 'Reproducir',
                ),
              );
            },
          ),
          if (_loaded)
            StreamBuilder<Duration>(
              stream: _player.positionStream,
              builder: (context, snapshot) {
                final duration = _player.duration ?? Duration.zero;
                final max = duration.inMilliseconds.toDouble();
                final position = snapshot.data ?? Duration.zero;
                return Column(
                  children: [
                    Slider(
                      value: position.inMilliseconds.toDouble().clamp(0.0, max),
                      max: max > 0 ? max : 1,
                      label: _clock(position),
                      onChanged: max > 0
                          ? (value) => _player.seek(
                              Duration(milliseconds: value.round()),
                            )
                          : null,
                    ),
                    Text('${_clock(position)} / ${_clock(duration)}'),
                  ],
                );
              },
            ),
          if (_error case final message?) CreationProblem(message),
        ],
      ),
    );
  }
}
