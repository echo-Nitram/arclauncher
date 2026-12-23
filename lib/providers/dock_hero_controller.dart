/*
 * Mi Launcher
 * Copyright (C) 2026 echo-Nitram
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:async';

import 'package:arclauncher/models/app.dart';
import 'package:arclauncher/models/watch_next_item.dart';
import 'package:arclauncher/providers/watch_next_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Decides what the big picture above the dock shows for the focused favorite:
/// what was being watched in that app when it shares it, otherwise the artwork
/// bundled for the app, otherwise nothing (the wallpaper stays).
class DockHeroController extends ChangeNotifier {
  static const _artDirectory = 'assets/app_art';

  /// Skips the apps passed over while moving quickly along the dock.
  static const focusDelay = Duration(milliseconds: 140);

  final WatchNextService _watchNext;
  final AssetBundle _bundle;

  /// A null value means the app has no bundled artwork.
  final Map<String, Uint8List?> _art = {};
  final Set<String> _loadingArt = {};
  List<App> _favorites = const [];
  App? _app;
  Timer? _focusTimer;
  bool _disposed = false;

  DockHeroController(this._watchNext, {AssetBundle? bundle}) : _bundle = bundle ?? rootBundle {
    _watchNext.addListener(_onWatchNextChanged);
  }

  App? get app => _app;

  WatchNextItem? get item => _app == null ? null : _itemFor(_app!.packageName);

  Uint8List? get image => _app == null ? null : _imageFor(_app!.packageName);

  /// Pictures of the apps next to the focused one, to have them ready.
  List<Uint8List> get neighborImages {
    final index = _favorites.indexWhere((a) => a.packageName == _app?.packageName);
    if (index < 0) return const [];
    return [index + 1, index - 1]
        .where((i) => i >= 0 && i < _favorites.length)
        .map((i) => _imageFor(_favorites[i].packageName))
        .whereType<Uint8List>()
        .toList();
  }

  void focusApp(App app, List<App> favorites) {
    _favorites = favorites;
    _focusTimer?.cancel();
    if (_app?.packageName == app.packageName) return;
    if (_app == null) {
      _show(app);
    } else {
      _focusTimer = Timer(focusDelay, () => _show(app));
    }
  }

  Future<void> openItem() async {
    final current = item;
    if (current != null) await _watchNext.launchItem(current);
  }

  void _show(App app) {
    _app = app;
    _prepareImages();
    notifyListeners();
  }

  void _onWatchNextChanged() {
    if (_app == null) return;
    _prepareImages();
    notifyListeners();
  }

  void _prepareImages() {
    final index = _favorites.indexWhere((a) => a.packageName == _app!.packageName);
    for (final i in {index, index + 1, index - 1}) {
      if (i < 0 || i >= _favorites.length) continue;
      final packageName = _favorites[i].packageName;
      final watched = _itemFor(packageName);
      if (watched != null && _watchNext.itemHasImage(watched)) {
        _watchNext.ensurePosterLoaded(_watchNext.getPosterUriForItem(watched));
      }
      unawaited(_loadArt(packageName));
    }
  }

  // Items come sorted by last use, so the first one is the most recent.
  WatchNextItem? _itemFor(String packageName) {
    for (final candidate in _watchNext.items) {
      if (candidate.packageName == packageName && candidate.title.trim().isNotEmpty) return candidate;
    }
    return null;
  }

  Uint8List? _imageFor(String packageName) {
    final watched = _itemFor(packageName);
    if (watched != null && _watchNext.itemHasImage(watched)) {
      final poster = _watchNext.getCachedPoster(_watchNext.getPosterUriForItem(watched));
      if (poster != null) return poster;
    }
    return _art[packageName];
  }

  Future<void> _loadArt(String packageName) async {
    if (_art.containsKey(packageName) || !_loadingArt.add(packageName)) return;
    Uint8List? bytes;
    try {
      bytes = (await _bundle.load('$_artDirectory/$packageName.jpg')).buffer.asUint8List();
    } on FlutterError {
      // Not every app has its own artwork.
    }
    _loadingArt.remove(packageName);
    _art[packageName] = bytes;
    if (!_disposed && bytes != null) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _focusTimer?.cancel();
    _watchNext.removeListener(_onWatchNextChanged);
    super.dispose();
  }
}
