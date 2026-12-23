
import 'package:arclauncher/models/watch_next_item.dart';
import 'package:arclauncher/providers/dock_hero_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

import '../mocks.dart';
import '../mocks.mocks.dart';

class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const netflix = 'com.netflix.ninja';
  final apps = [
    fakeApp(packageName: netflix, name: 'Netflix', version: '1'),
    fakeApp(packageName: 'com.disney.disneyplus', name: 'Disney+', version: '1'),
    fakeApp(packageName: 'sin.imagen', name: 'Otra', version: '1'),
  ];

  MockWatchNextService service(List<WatchNextItem> items) {
    final mock = MockWatchNextService();
    when(mock.items).thenReturn(items);
    when(mock.itemHasImage(any)).thenReturn(true);
    when(mock.getPosterUriForItem(any)).thenReturn('poster');
    return mock;
  }

  testWidgets('uses the bundled artwork, or nothing for unknown apps', (tester) async {
    final hero = DockHeroController(service([]), bundle: _Bundle());
    addTearDown(hero.dispose);
    await tester.runAsync(() async {
      hero.focusApp(apps[0], apps);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(hero.image, isNotNull);
    expect(hero.image, same(hero.image));
    expect(hero.neighborImages, hasLength(1));

    hero.focusApp(apps[2], apps);
    await tester.pump(DockHeroController.focusDelay);
    expect(hero.app, apps[2]);
    expect(hero.image, isNull);
  });

  testWidgets('prefers the poster of the most recent program', (tester) async {
    final poster = Uint8List.fromList([1]);
    final mock = service([
      WatchNextItem(id: 1, title: 'Nueva', packageName: netflix),
      WatchNextItem(id: 2, title: 'Vieja', packageName: netflix),
    ]);
    when(mock.getCachedPoster('poster')).thenReturn(poster);
    final hero = DockHeroController(mock, bundle: _Bundle());
    addTearDown(hero.dispose);
    hero.focusApp(apps[0], apps);

    expect(hero.item!.title, 'Nueva');
    expect(hero.image, same(poster));
    verify(mock.ensurePosterLoaded('poster')).called(1);
  });

  testWidgets('ignores apps passed over quickly', (tester) async {
    final hero = DockHeroController(service([]), bundle: _Bundle());
    addTearDown(hero.dispose);
    hero.focusApp(apps[0], apps);
    hero.focusApp(apps[1], apps);
    hero.focusApp(apps[2], apps);
    expect(hero.app, apps[0]);
    await tester.pump(DockHeroController.focusDelay);
    expect(hero.app, apps[2]);
  });
}
