import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/playlist_model.dart';
import '../data/repository/playlist_repository.dart';

// Playlist list state
final playlistNotifierProvider =
AsyncNotifierProvider<PlaylistNotifier, List<PlaylistModel>>(
    PlaylistNotifier.new);

class PlaylistNotifier extends AsyncNotifier<List<PlaylistModel>> {
  @override
  Future<List<PlaylistModel>> build() =>
      ref.read(playlistRepositoryProvider).getPlaylists();
}

// Player state
class PlayerState {
  final List<TrackModel> tracks;
  final int index;
  final bool playing;
  final Duration position;
  final Duration total;

  const PlayerState({
    this.tracks = const [],
    this.index = 0,
    this.playing = false,
    this.position = Duration.zero,
    this.total = Duration.zero,
  });

  TrackModel? get current => tracks.isEmpty ? null : tracks[index];
  bool get isVideo => current?.postType == 'video';

  PlayerState copyWith({
    List<TrackModel>? tracks, int? index, bool? playing,
    Duration? position, Duration? total,
  }) => PlayerState(
    tracks: tracks ?? this.tracks,
    index: index ?? this.index,
    playing: playing ?? this.playing,
    position: position ?? this.position,
    total: total ?? this.total,
  );
}

final playerNotifierProvider =
StateNotifierProvider<PlayerNotifier, PlayerState>(
        (_) => PlayerNotifier());
class PlayerNotifier extends StateNotifier<PlayerState> {
  PlayerNotifier() : super(const PlayerState());
}
// Single playlist by ID (looks up from already-fetched list)
final playlistByIdProvider = Provider.family<PlaylistModel?, int>((ref, id) {
  final state = ref.watch(playlistNotifierProvider);
  return state.whenOrNull(
    data: (playlists) => playlists.firstWhere(
          (p) => p.id == id,
      orElse: () => throw Exception('Playlist not found'),
    ),
  );
});