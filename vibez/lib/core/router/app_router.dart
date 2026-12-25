import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'routes.dart';
export 'routes.dart';

class AppRouter {
  static final AppRouter instance = AppRouter._();
  late final GoRouter _router;

  /// Set once the splash screen has loaded a signed-in user.
  bool sessionReady = false;
  String? _pendingLink;

  /// Plays a shared song. Songs have no screen of their own.
  void Function(String songId)? onSongLink;

  static final _shareLink = RegExp(
    r'^/(song|album|artist|playlist|room|user)/[\w~-]+$',
  );

  AppRouter._() {
    _router = GoRouter(
      initialLocation: RouteLocation.splash,
      // A browser refresh must not skip the splash screen, which loads the user.
      // On Android the opening location can be a share link, so keep it there.
      overridePlatformDefaultLocation: kIsWeb,
      redirect: (context, state) {
        // Share links arrive as vibez://open/<type>/<id>. Land on a normal screen
        // first so the user is loaded and "back" has somewhere to go.
        if (state.uri.scheme != 'vibez') return null;
        _pendingLink = _shareLink.hasMatch(state.uri.path)
            ? state.uri.path
            : null;
        if (!sessionReady) return RouteLocation.splash;
        Future.microtask(openPendingLink);
        return RouteLocation.discover;
      },
      routes: [
        GoRoute(
          path: RouteLocation.splash,
          name: RouteName.splash,
          builder: (context, state) => SplashScreen(),
        ),
        GoRoute(
          path: RouteLocation.welcome,
          name: RouteName.welcome,
          builder: (context, state) => WelcomeScreen(),
        ),
        GoRoute(
          path: RouteLocation.login,
          name: RouteName.login,
          builder: (context, state) => LoginScreen(),
        ),
        GoRoute(
          path: RouteLocation.register,
          name: RouteName.register,
          builder: (context, state) => RegisterScreen(),
        ),
        GoRoute(
          path: RouteLocation.forgotPassword,
          name: RouteName.forgotPassword,
          builder: (context, state) => ForgotPasswordScreen(),
        ),
        GoRoute(
          path: RouteLocation.playlistAdd,
          name: RouteName.playlistAdd,
          builder: (context, state) {
            final playlist = state.extra as Playlist?;
            return PlaylistAddScreen(playlist: playlist);
          },
        ),
        GoRoute(
          path: RouteLocation.roomAdd,
          name: RouteName.roomAdd,
          builder: (context, state) {
            final room = state.extra as Room?;
            return AddRoomScreen(room: room);
          },
        ),
        GoRoute(
          path: RouteLocation.editProfile,
          name: RouteName.editProfile,
          builder: (context, state) => const EditProfileScreen(),
        ),
        GoRoute(
          path: RouteLocation.roomDetail,
          name: RouteName.roomDetail,
          builder: (context, state) {
            final id = state.pathParameters['id']!;
            return RoomDetailsScreen(roomId: id);
          },
        ),
        GoRoute(
          path: RouteLocation.roomPlayer,
          name: RouteName.roomPlayer,
          builder: (context, state) {
            final id = state.pathParameters['id']!;
            return RoomPlayerScreen(roomId: id);
          },
        ),
        GoRoute(
          path: RouteLocation.roomDj,
          name: RouteName.roomDj,
          builder: (context, state) {
            final id = state.pathParameters['id']!;
            return DjControlScreen(roomId: id);
          },
        ),
        ShellRoute(
          builder: (context, state, child) {
            return AppShell(location: state.matchedLocation, child: child);
          },
          routes: [
            GoRoute(
              path: RouteLocation.discover,
              name: RouteName.discover,
              builder: (context, state) =>
                  LandingScreen(currentPage: Page.discover),
            ),
            GoRoute(
              path: RouteLocation.profile,
              name: RouteName.profile,
              builder: (context, state) {
                return ProfileScreen(onBack: () {});
              },
            ),
            GoRoute(
              path: RouteLocation.playlistDetail,
              name: RouteName.playlistDetail,
              builder: (context, state) {
                final id = state.pathParameters['id']!;
                return PlaylistDetailScreen(playlistId: id);
              },
            ),
            GoRoute(
              path: RouteLocation.albumDetail,
              name: RouteName.albumDetail,
              builder: (context, state) {
                final id = state.pathParameters['id']!;
                return AlbumDetailScreen(albumId: id);
              },
            ),
            GoRoute(
              path: RouteLocation.artistDetail,
              name: RouteName.artistDetail,
              builder: (context, state) {
                final id = state.pathParameters['id']!;
                return ArtistDetailScreen(artistId: id);
              },
            ),
            GoRoute(
              path: RouteLocation.artistSongs,
              name: RouteName.artistSongs,
              builder: (context, state) {
                final id = state.pathParameters['id']!;
                final extra = state.extra as Map<String, String>? ?? {};
                return ArtistSongsScreen(
                  artistId: id,
                  artistName: extra['artistName'] ?? '',
                  browseId: extra['browseId'] ?? '',
                );
              },
            ),
            GoRoute(
              path: RouteLocation.artistAlbums,
              name: RouteName.artistAlbums,
              builder: (context, state) {
                final id = state.pathParameters['id']!;
                final extra = state.extra as Map<String, String>? ?? {};
                return ArtistAlbumsScreen(
                  artistId: id,
                  artistName: extra['artistName'] ?? '',
                  browseId: extra['browseId'],
                  params: extra['params'],
                );
              },
            ),
            GoRoute(
              path: RouteLocation.playlistAddSong,
              name: RouteName.playlistAddSong,
              builder: (context, state) {
                final extra = state.extra as Map<String, String>? ?? {};
                return PlaylistAddSongScreen(
                  playlistId: extra['playlistId'] ?? '',
                  playlistName: extra['playlistName'] ?? 'Playlist',
                );
              },
            ),
            GoRoute(
              path: RouteLocation.userProfile,
              name: RouteName.userProfile,
              builder: (context, state) {
                final id = state.pathParameters['id']!;
                return UserProfileScreen(userId: id);
              },
            ),
          ],
        ),
      ],
    );
  }

  GoRouter get router => _router;

  void openPendingLink() {
    final link = _pendingLink;
    _pendingLink = null;
    if (link == null) return;
    if (link.startsWith('/song/')) {
      onSongLink?.call(link.substring('/song/'.length));
    } else {
      _router.push(link);
    }
  }

  void go(String location, {Object? extra}) =>
      _router.go(location, extra: extra);

  Future<T?> push<T extends Object?>(String location, {Object? extra}) =>
      _router.push<T>(location, extra: extra);

  Future<T?> pushReplacement<T extends Object?>(
    String location, {
    Object? extra,
  }) => _router.pushReplacement<T>(location, extra: extra);

  void pop<T extends Object?>([T? result]) => _router.pop<T>(result);
}
