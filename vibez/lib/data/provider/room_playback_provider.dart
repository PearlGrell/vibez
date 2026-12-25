import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibez/data/models/song.dart';
import 'package:vibez/data/provider/room_provider.dart';
import 'package:vibez/core/network/api_client.dart';
import 'package:vibez/core/utils/app_snackbar.dart';
import 'package:vibez/data/provider/song_cache_provider.dart';
import 'package:vibez/data/services/player_audio_service.dart';

class RoomPlaybackState {
  final Song? currentSong;
  final bool playing;
  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final LoadState playbackLoadState;

  const RoomPlaybackState({
    this.currentSong,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.playbackLoadState = LoadState.idle,
  });

  RoomPlaybackState copyWith({
    Song? currentSong,
    bool? playing,
    Duration? position,
    Duration? duration,
    Duration? bufferedPosition,
    LoadState? playbackLoadState,
    bool clearCurrentSong = false,
  }) {
    return RoomPlaybackState(
      currentSong: clearCurrentSong ? null : (currentSong ?? this.currentSong),
      playing: playing ?? this.playing,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      playbackLoadState: clearCurrentSong ? LoadState.idle : (playbackLoadState ?? this.playbackLoadState),
    );
  }
}

final roomPlaybackProvider = NotifierProvider.autoDispose<RoomPlaybackNotifier, RoomPlaybackState>(
  RoomPlaybackNotifier.new,
);

class RoomPlaybackNotifier extends Notifier<RoomPlaybackState> {
  StreamSubscription? _positionSub;
  StreamSubscription? _durationSub;
  StreamSubscription? _bufferedPositionSub;
  StreamSubscription? _playingSub;
  Timer? _syncTimer;

  String? _currentLoadedSongId;
  Duration _serverTimeOffset = Duration.zero;

  // Seeking reloads the stream, which takes time. Aim ahead by that much, and
  // leave time between seeks, or playback keeps falling behind and never starts.
  static const _maxDrift = Duration(seconds: 1);
  static const _seekGap = Duration(seconds: 15);
  static const _maxLead = Duration(seconds: 5);
  DateTime? _lastSeek;
  Duration _seekLead = Duration.zero;
  String? _lostSongId;

  void _onAudioLost(String songId) {
    if (songId != _currentLoadedSongId || songId == _lostSongId) return;
    _lostSongId = songId; // say it once per song
    state = state.copyWith(playbackLoadState: LoadState.error);
    AppSnackbar.show(
      message: "YouTube stopped sending this song. Try another one.",
      type: AppSnackType.error,
    );
  }

  @override
  RoomPlaybackState build() {
    final roomId = ref.watch(activeRoomIdProvider);

    if (roomId == null) {
      _syncTimer?.cancel();
      _syncTimer = null;
      _cancelSubscriptions();
      _currentLoadedSongId = null;
      _serverTimeOffset = Duration.zero;
      Future.microtask(() {
        PlayerAudioService.roomHandler.stopLocal();
        PlayerAudioService.switchToPlayer();
      });
      return const RoomPlaybackState();
    }

    ref.onDispose(() {
      _syncTimer?.cancel();
      _syncTimer = null;
      _cancelSubscriptions();
      _currentLoadedSongId = null;
      _serverTimeOffset = Duration.zero;
      PlayerAudioService.roomHandler.stopLocal();
      PlayerAudioService.switchToPlayer();
    });

    Future.microtask(() {
      PlayerAudioService.switchToRoom();
    });

    if (_positionSub == null) {
      _setupSubscriptions();
      _syncTimer?.cancel();
      _syncTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        final rId = ref.read(activeRoomIdProvider);
        if (rId != null) {
          final room = ref.read(roomProvider(rId)).room;
          if (room != null) {
            _syncPlayback(room.startedAt, room.playing);
          }
        }
      });
      Future.microtask(() async {
        final offset = await ApiClient.instance.getServerTimeOffset();
        _serverTimeOffset = offset;
        final currentRoom = ref.read(roomProvider(roomId)).room;
        if (currentRoom != null) {
          _syncPlayback(currentRoom.startedAt, currentRoom.playing);
        }
      });
    }

    ref.listen(roomProvider(roomId), (previous, next) {
      final room = next.room;
      if (room != null) {
        final currentSong = room.currentSong;
        if (currentSong != null) {
          if (_currentLoadedSongId != currentSong.id) {
            _currentLoadedSongId = currentSong.id;
            _loadAndPlay(currentSong, room.startedAt, room.playing);
          } else {
            _syncPlayback(room.startedAt, room.playing);
          }
        } else {
          _currentLoadedSongId = null;
          PlayerAudioService.roomHandler.stopLocal();
          state = state.copyWith(clearCurrentSong: true, playing: false);
        }
      }
    });

    final initialRoom = ref.read(roomProvider(roomId)).room;
    if (initialRoom != null) {
      final currentSong = initialRoom.currentSong;
      if (currentSong != null) {
        _currentLoadedSongId = currentSong.id;
        Future.microtask(() => _loadAndPlay(currentSong, initialRoom.startedAt, initialRoom.playing));
      }
    }

    return RoomPlaybackState(
      currentSong: initialRoom?.currentSong,
      playing: PlayerAudioService.roomHandler.playbackState.value.playing,
      position: PlayerAudioService.roomHandler.position,
      duration: Duration(seconds: initialRoom?.currentSong?.duration ?? 0),
      bufferedPosition: PlayerAudioService.roomHandler.playbackState.value.bufferedPosition,
    );
  }

  void _setupSubscriptions() {
    _cancelSubscriptions();

    final roomHandler = PlayerAudioService.roomHandler;
    roomHandler.onAudioLost = _onAudioLost;

    _positionSub = roomHandler.positionStream.listen((pos) {
      state = state.copyWith(position: pos);
    });

    _durationSub = roomHandler.durationStream.listen((dur) {
      if (dur != null) {
        state = state.copyWith(duration: dur);
      }
    });

    _bufferedPositionSub = roomHandler.bufferedPositionStream.listen((buf) {
      state = state.copyWith(bufferedPosition: buf);
    });

    _playingSub = roomHandler.playingStream.listen((playing) {
      state = state.copyWith(playing: playing);
    });
  }

  void _cancelSubscriptions() {
    PlayerAudioService.roomHandler.onAudioLost = null;
    _positionSub?.cancel();
    _positionSub = null;
    _durationSub?.cancel();
    _durationSub = null;
    _bufferedPositionSub?.cancel();
    _bufferedPositionSub = null;
    _playingSub?.cancel();
    _playingSub = null;
  }

  Future<void> _loadAndPlay(Song song, DateTime? startedAt, bool shouldPlay) async {
    state = state.copyWith(
      currentSong: song,
      playbackLoadState: LoadState.loading,
    );

    try {
      final cache = ref.read(songCacheProvider.notifier);
      _lastSeek = DateTime.now();
      _lostSongId = null;
      _seekLead = Duration.zero;

      // Audio links expire, so a failed one is fetched again once.
      for (var attempt = 0; attempt < 2; attempt++) {
        final playbackInfo = await cache.fetchPlaybackInfo(song.id);
        if (!ref.mounted || _currentLoadedSongId != song.id) return;
        if (playbackInfo != null) {
          final loaded = await PlayerAudioService.roomHandler.playUrl(
            song,
            playbackInfo.playbackUrl,
            startedAt,
            _serverTimeOffset,
            shouldPlay,
            headers: playbackInfo.headers,
            mimeType: playbackInfo.mimeType,
          );
          if (!ref.mounted || _currentLoadedSongId != song.id) return;
          if (loaded) {
            state = state.copyWith(playbackLoadState: LoadState.success);
            return;
          }
        }
        cache.evictPlaybackInfo(song.id);
      }
    } catch (_) {
      if (!ref.mounted || _currentLoadedSongId != song.id) return;
    }
    state = state.copyWith(playbackLoadState: LoadState.error);
    AppSnackbar.show(
      message: "Couldn't load '${song.title}'. Try another song.",
      type: AppSnackType.error,
    );
  }

  void _syncPlayback(DateTime? startedAt, bool shouldPlay) {
    final roomHandler = PlayerAudioService.roomHandler;
    final isPlaying = roomHandler.playbackState.value.playing;

    if (shouldPlay) {
      // Still loading: seeking now would only start the loading over.
      if (!roomHandler.isReady) return;

      if (!isPlaying) {
        roomHandler.play();
        return;
      }

      if (startedAt != null) {
        final now = DateTime.now();
        final elapsed = now.add(_serverTimeOffset).difference(startedAt);
        final behind = elapsed - roomHandler.position;
        final last = _lastSeek;
        if (behind.abs() <= _maxDrift || elapsed >= state.duration) return;
        if (last != null && now.difference(last) < _seekGap) return;

        final lead = _seekLead + behind;
        _seekLead = lead < Duration.zero || lead > _maxLead
            ? Duration.zero
            : lead;
        _lastSeek = now;
        roomHandler.seek(elapsed + _seekLead);
      }
    } else {
      if (isPlaying) {
        roomHandler.pause();
      }
    }
  }
}
