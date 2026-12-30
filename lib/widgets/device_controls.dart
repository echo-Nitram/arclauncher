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

import 'package:arclauncher/providers/hub_service.dart';
import 'package:arclauncher/widgets/lamp_controls.dart';
import 'package:flutter/material.dart';

/// The functions of any device, as the hub describes them. A kind of device
/// added to the hub needs no change here.
class DeviceControls extends StatefulWidget {
  final HubService hub;
  final HubDevice device;

  const DeviceControls({super.key, required this.hub, required this.device});

  @override
  State<DeviceControls> createState() => _DeviceControlsState();
}

class _DeviceControlsState extends State<DeviceControls> {
  /// Option marked in each choice, until it is applied.
  final Map<String, int> _marked = {};
  String _help = '';

  HubService get hub => widget.hub;
  HubDevice get device => widget.device;

  bool get _es => Localizations.localeOf(context).languageCode == 'es';

  @override
  Widget build(BuildContext context) {
    final message = hub.failed
        ? (hub.failure.isNotEmpty
              ? hub.failure
              : _es
              ? 'No respondió. Probá de nuevo.'
              : 'It did not answer. Try again.')
        : _help;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!device.available || device.controls.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              !device.available
                  ? (_es
                        ? 'Sin conexión. Fijate que esté enchufado y con Wi-Fi.'
                        : 'Not reachable. Check its power and Wi-Fi.')
                  : (_es ? 'No tiene nada para manejar desde acá.' : 'There is nothing to control from here.'),
              style: const TextStyle(color: Color(0xFFB9C0C1), fontSize: 14, height: 1.35),
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            cacheExtent: 2000,
            children: [for (final (i, control) in device.controls.indexed) _line(control, autofocus: i == 0)],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(hub.failed ? 0xFFF2B66D : 0xFFB9C0C1), fontSize: 13),
        ),
      ],
    );
  }

  Widget _line(HubControl control, {required bool autofocus}) {
    final done = hub.done == '${device.id}/${control.id}' ? (_es ? 'Listo' : 'Done') : '';
    final value = control.value;
    final change = _es ? '◀ ▶ cambia' : '◀ ▶ changes';
    var text = done;
    var help = '';
    ValueChanged<int>? onMove;
    VoidCallback? onSelect;
    Widget? child;

    switch (control.kind) {
      case 'toggle':
        text = value == null ? '' : (value == true ? (_es ? 'Sí' : 'Yes') : 'No');
        help = _es ? 'OK prende y apaga' : 'OK switches';
        onSelect = () => hub.run(device, control, value != true);
      case 'range':
        final current = (value as num?)?.toInt();
        text = current == null ? '' : '$current${control.unit}';
        help = change;
        onMove = (step) => hub.run(
          device,
          control,
          ((current ?? control.min) + step * control.step).clamp(control.min, control.max),
        );
        child = ControlBar(value: ((current ?? control.min) - control.min) / (control.max - control.min));
      case 'choice' when control.options.isNotEmpty:
        final options = control.options;
        final current = options.indexWhere((o) => o.value == value);
        final marked = (_marked[control.id] ?? (current < 0 ? 0 : current)).clamp(0, options.length - 1);
        text = current >= 0 ? options[current].label : done;
        help = _es ? '◀ ▶ elige  ·  OK aplica' : '◀ ▶ chooses  ·  OK applies';
        onMove = (step) => setState(() => _marked[control.id] = (marked + step) % options.length);
        onSelect = () => hub.run(device, control, options[marked].value);
        child = ControlChips(labels: [for (final o in options) o.label], selected: marked);
      case 'step':
        text = '◀ ▶';
        help = change;
        onMove = (step) => hub.run(device, control, step);
      case 'action':
        help = _es ? 'OK lo hace' : 'OK does it';
        onSelect = () => hub.run(device, control);
      default:
        text = value?.toString() ?? '';
    }
    return ControlLine(
      key: ValueKey(control.id),
      title: control.label,
      value: text,
      autofocus: autofocus,
      onFocus: () => setState(() => _help = help),
      onMove: onMove,
      onSelect: onSelect,
      child: child,
    );
  }
}
