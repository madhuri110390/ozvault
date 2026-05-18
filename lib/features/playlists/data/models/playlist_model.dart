// ─── playlist_model.dart ──────────────────────────────────────────────────────
//
// API response confirmed — all keys are camelCase:
//   audioUrl, videoUrl, image, trackCount, songCount, videoCount, createdAt
// ─────────────────────────────────────────────────────────────────────────────

class TrackModel {
  final int     id;
  final String  title;
  final String  artist;
  final String  postType;   // "audio" | "video"
  final String  duration;
  final String? image;
  final String? audioUrl;
  final String? videoUrl;

  // Extra fields from API (useful for UI logic)
  final bool    isPurchased;
  final bool    isFree;
  final String? price;
  final String? genre;

  const TrackModel({
    required this.id,
    required this.title,
    required this.artist,
    required this.postType,
    required this.duration,
    required this.isPurchased,
    required this.isFree,
    this.image,
    this.audioUrl,
    this.videoUrl,
    this.price,
    this.genre,
  });

  factory TrackModel.fromJson(Map<String, dynamic> j) {
    // ── DEBUG: uncomment to verify keys in logcat ─────────────────────────
    // debugPrint('[TrackModel] keys=${j.keys.toList()} data=$j');
    // ─────────────────────────────────────────────────────────────────────

    return TrackModel(
      id:          j['id'] as int,
      title:       j['title']     ?? '',
      artist:      j['artist']    ?? '',
      postType:    j['post_type'] ?? 'audio',   // snake_case from API
      duration:    j['duration']  ?? '0:00',

      // API confirmed: camelCase for these three
      image:       j['image']    as String?,
      audioUrl:    j['audioUrl'] as String?,
      videoUrl:    j['videoUrl'] as String?,

      isPurchased: j['is_purchased'] as bool? ?? false,
      isFree:      j['is_free']      as bool? ?? false,
      price:       j['price']        as String?,
      genre:       j['genre']        as String?,
    );
  }
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'post_type': postType,
      'duration': duration,
      'image': image,
      'audioUrl': audioUrl,
      'videoUrl': videoUrl,
      'is_purchased': isPurchased,
      'is_free': isFree,
      'price': price,
      'genre': genre,
    };
  }
  // The URL to actually play / download — picks correct field by postType.
  String? get playbackUrl =>
      postType == 'video' ? videoUrl : audioUrl;

  // True if this track can be played (has a non-empty URL).
  bool get hasPlaybackUrl {
    final u = playbackUrl;
    return u != null && u.trim().isNotEmpty;
  }

  @override
  String toString() =>
      'TrackModel(id=$id, postType=$postType, '
          'audioUrl=$audioUrl, videoUrl=$videoUrl, image=$image)';
}

// ─────────────────────────────────────────────────────────────────────────────

class PlaylistModel {
  final int    id;
  final String name;
  final String creator;
  final String? image;
  final int    trackCount;   // from API: "trackCount"
  final int    songCount;
  final int    videoCount;
  final String duration;
  final String createdAt;
  final List<TrackModel> audios;
  final List<TrackModel> videos;

  const PlaylistModel({
    required this.id,
    required this.name,
    required this.creator,
    required this.trackCount,
    required this.songCount,
    required this.videoCount,
    required this.duration,
    required this.createdAt,
    required this.audios,
    required this.videos,
    this.image,
  });

  factory PlaylistModel.fromJson(Map<String, dynamic> j) {
    return PlaylistModel(
      id:         j['id']         as int,
      name:       j['name']       ?? '',
      creator:    j['creator']    ?? '',
      image:      j['image']      as String?,   // camelCase confirmed
      trackCount: j['trackCount'] as int? ?? 0, // camelCase confirmed
      songCount:  j['songCount']  as int? ?? 0,
      videoCount: j['videoCount'] as int? ?? 0,
      duration:   j['duration']   ?? '0:00',
      createdAt:  j['createdAt']  ?? '',        // camelCase confirmed

      audios: (j['audios'] as List? ?? [])
          .map((e) => TrackModel.fromJson(e as Map<String, dynamic>))
          .toList(),

      videos: (j['videos'] as List? ?? [])
          .map((e) => TrackModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  // All tracks: audios first, then videos.
  List<TrackModel> get allTracks => [...audios, ...videos];


  int get actualTrackCount => audios.length + videos.length;
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'creator': creator,
      'image': image,
      'trackCount': trackCount,
      'songCount': songCount,
      'videoCount': videoCount,
      'duration': duration,
      'createdAt': createdAt,
      'audios': audios.map((e) => e.toJson()).toList(),
      'videos': videos.map((e) => e.toJson()).toList(),
    };
  }
  @override
  String toString() =>
      'PlaylistModel(id=$id, name=$name, '
          'audios=${audios.length}, videos=${videos.length})';
}