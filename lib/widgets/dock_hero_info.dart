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

import 'package:arclauncher/models/watch_next_item.dart';
import 'package:arclauncher/providers/dock_hero_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _accent = Color(0xFFF2C879);
const _light = Color(0xFFF4F1EA);
const _muted = Color(0xFFD5D8D6);
const _dark = Color(0xFF0B1820);

/// Texts of this feature. Kept out of the shared translation files so that
/// merging new upstream versions does not conflict.
class DockHeroTexts {
  final bool _es;

  DockHeroTexts(Locale locale) : _es = locale.languageCode == 'es';

  String continueIn(String app) => _es ? 'Seguir viendo en $app' : 'Continue watching in $app';
  String get resume => _es ? 'Seguir viendo' : 'Resume';
  String season(String n) => _es ? 'Temporada $n' : 'Season $n';
  String episode(String n) => _es ? 'episodio $n' : 'episode $n';

  String remaining(int minutes) {
    final hours = minutes ~/ 60, rest = minutes % 60;
    final time = [if (hours > 0) '$hours h', if (rest > 0 || hours == 0) '$rest min'].join(' ');
    return _es ? 'te quedan $time' : '$time left';
  }

  String details(WatchNextItem item) {
    final seasonNumber = item.seasonNumber?.trim() ?? '';
    final episodeNumber = item.episodeNumber?.trim() ?? '';
    final numbers = [
      if (seasonNumber.isNotEmpty) season(seasonNumber),
      if (episodeNumber.isNotEmpty) episode(episodeNumber),
    ].join(', ');
    final minutes = remainingMinutes(item);
    final text = [if (numbers.isNotEmpty) numbers, if (minutes != null) remaining(minutes)].join(' · ');
    return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
  }
}

/// Null when the app does not say how long the program is or where it stopped.
int? remainingMinutes(WatchNextItem item) {
  final duration = item.duration ?? 0;
  final progress = item.progressPercent ?? 0;
  if (duration <= 0 || progress <= 0 || progress >= 100) return null;
  return (duration * (100 - progress) / 100 / Duration.millisecondsPerMinute).ceil();
}

/// Title block above the dock for the favorite in focus.
class DockHeroInfo extends StatelessWidget {
  final DockHeroController controller;
  final FocusNode resumeFocusNode;
  final VoidCallback onUp;
  final VoidCallback onDown;

  /// Takes this place while no app was chosen.
  final Widget? home;

  const DockHeroInfo({
    super.key,
    this.home,
    required this.controller,
    required this.resumeFocusNode,
    required this.onUp,
    required this.onDown,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final app = controller.app;
      if (app == null && home == null) return const SizedBox.shrink();
      final item = controller.item;
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        // Only the entering block may hold the focusable button.
        transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
        layoutBuilder: (current, previous) => current ?? const SizedBox.shrink(),
        child: app == null ? home : Align(
          key: ValueKey('${app.packageName}/${item?.id}'),
          alignment: Alignment.bottomLeft,
          child: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: item == null ? _appOnly(app.name) : _watching(context, app.name, item),
            ),
          ),
        ),
      );
    },
  );

  List<Widget> _appOnly(String name) => [_title(name)];

  List<Widget> _watching(BuildContext context, String appName, WatchNextItem item) {
    final texts = DockHeroTexts(Localizations.localeOf(context));
    final details = texts.details(item);
    final progress = (item.progressPercent ?? 0).clamp(0, 100);
    return [
      Text(
        texts.continueIn(appName),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _accent, fontSize: 15, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 4),
      _title(item.title.trim()),
      if (details.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          details,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted, fontSize: 15),
        ),
      ],
      if (progress > 0) ...[
        const SizedBox(height: 10),
        SizedBox(
          width: 240,
          child: LinearProgressIndicator(
            value: progress / 100,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
            color: _accent,
            backgroundColor: _light.withValues(alpha: 0.28),
          ),
        ),
      ],
      const SizedBox(height: 14),
      _ResumeButton(
        label: texts.resume,
        focusNode: resumeFocusNode,
        onPressed: controller.openItem,
        onUp: onUp,
        onDown: onDown,
      ),
    ];
  }

  Widget _title(String text) => Text(
    text,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontFamily: 'BricolageGrotesque', color: _light, fontSize: 42, height: 1.05, fontWeight: FontWeight.w800, letterSpacing: -0.9),
  );
}

class _ResumeButton extends StatelessWidget {
  final String label;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final VoidCallback onUp;
  final VoidCallback onDown;

  const _ResumeButton({
    required this.label,
    required this.focusNode,
    required this.onPressed,
    required this.onUp,
    required this.onDown,
  });

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    final isMove = key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown;
    final isSide = key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight;
    if (isSide) return KeyEventResult.handled;
    if (!isMove) return KeyEventResult.ignored;
    if (event is KeyDownEvent) key == LogicalKeyboardKey.arrowUp ? onUp() : onDown();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onKey,
    child: ListenableBuilder(
      listenable: focusNode,
      builder: (context, _) {
        final focused = focusNode.hasFocus;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: focused ? _light : _light.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              focusNode: focusNode,
              focusColor: Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                child: Text(
                  label,
                  style: TextStyle(color: focused ? _dark : _light, fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
