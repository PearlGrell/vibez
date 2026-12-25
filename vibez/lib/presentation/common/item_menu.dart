import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibez/core/router/app_router.dart';
import 'package:vibez/core/theme/colors.dart';
import 'package:vibez/core/utils/app_snackbar.dart';
import 'package:vibez/core/utils/share_util.dart';
import 'package:vibez/data/models/album.dart';
import 'package:vibez/data/models/artist.dart';
import 'package:vibez/data/models/search_result.dart';
import 'package:vibez/data/provider/user_provider.dart';
import 'package:vibez/presentation/common/album_art_cover.dart';
import 'package:vibez/presentation/common/song_options_bottom_sheet.dart';

Future<void> shareItem(
  ShareMode type,
  String id,
  String title, {
  String? image,
}) async {
  final ok = await ShareUtil(
    shareMode: type,
    id: id,
    title: title,
    url: image,
  ).share();
  if (!ok) {
    AppSnackbar.show(message: 'Failed to share', type: AppSnackType.error);
  }
}

void showSongMenu(BuildContext context, SearchSong song) =>
    _showSheet(context, SongOptionsBottomSheet(song: song));

/// The long-press menu of a room, album, artist or playlist.
void showItemMenu(
  BuildContext context, {
  required ShareMode type,
  required String id,
  required String title,
  String? image,
}) => _showSheet(
  context,
  _ItemMenu(type: type, id: id, title: title, image: image),
);

void _showSheet(BuildContext context, Widget sheet) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => sheet,
  );
}

/// Asks first. True once the room is gone.
Future<bool> confirmDeleteRoom(
  BuildContext context,
  UserNotifier user,
  String id,
  String name, {
  Future<void> Function()? beforeDelete,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Delete room?'),
      content: Text("'$name' and its queue will be deleted for everyone."),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text(
            'Delete',
            style: TextStyle(color: AppColors.danger),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  try {
    await beforeDelete?.call();
  } catch (_) {
    // Leaving the room is a courtesy. Delete it anyway.
  }
  final deleted = await user.deleteRoom(id);
  if (deleted) {
    AppSnackbar.show(message: 'Room deleted', type: AppSnackType.success);
  }
  return deleted;
}

class _ItemMenu extends ConsumerWidget {
  final ShareMode type;
  final String id;
  final String title;
  final String? image;

  const _ItemMenu({
    required this.type,
    required this.id,
    required this.title,
    this.image,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider);
    final notifier = ref.read(userProvider.notifier);
    final navigator = Navigator.of(context);
    final myRoom = type == ShareMode.room
        ? user?.myRooms?.where((r) => r.id == id).firstOrNull
        : null;

    Widget option(
      IconData icon,
      String label,
      VoidCallback onTap, {
      Color color = AppColors.text,
    }) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      leading: Icon(icon, color: color),
      title: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
      onTap: () {
        navigator.pop();
        onTap();
      },
    );

    final saved = switch (type) {
      ShareMode.album => user?.likedAlbums?.any((a) => a.id == id) ?? false,
      ShareMode.artist =>
        user?.followedArtists?.any((a) => a.id == id) ?? false,
      _ => false,
    };

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 16),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: AlbumArtCover(
                  seed: title,
                  size: 48,
                  radius: type == ShareMode.artist ? 24 : 10,
                  child: image != null && image!.startsWith('http')
                      ? Image.network(
                          image!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        )
                      : null,
                ),
                title: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  type.name[0].toUpperCase() + type.name.substring(1),
                  style: const TextStyle(color: AppColors.text2),
                ),
              ),
              const Divider(color: AppColors.hairlineLight),
              option(
                Icons.open_in_new_rounded,
                'Open',
                () => AppRouter.instance.push('/${type.name}/$id'),
              ),
              if (type == ShareMode.album)
                option(
                  saved ? Icons.favorite : Icons.favorite_border,
                  saved ? 'Unlike' : 'Like',
                  () => saved
                      ? notifier.unlikeAlbum(id)
                      : notifier.likeAlbum(
                          Album(id: id, title: title, thumbnail: image),
                        ),
                ),
              if (type == ShareMode.artist)
                option(
                  saved ? Icons.person_remove_outlined : Icons.person_add_alt,
                  saved ? 'Unfollow' : 'Follow',
                  () => saved
                      ? notifier.unfollowArtist(id)
                      : notifier.followArtist(
                          Artist(id: id, name: title, thumbnail: image),
                        ),
                ),
              option(
                Icons.ios_share_rounded,
                'Share',
                () => shareItem(type, id, title, image: image),
              ),
              if (myRoom != null) ...[
                option(
                  Icons.edit_outlined,
                  'Edit room',
                  () => AppRouter.instance.push('/room-add', extra: myRoom),
                ),
                option(
                  Icons.delete_outline_rounded,
                  'Delete room',
                  () => confirmDeleteRoom(
                    navigator.context,
                    notifier,
                    id,
                    title,
                  ),
                  color: AppColors.danger,
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
