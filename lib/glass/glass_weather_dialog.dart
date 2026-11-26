/*
 * Glass theme: dialog to set the weather city and unit.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'glass_weather_service.dart';

Future<void> showGlassWeatherDialog(BuildContext context) {
  return showDialog(context: context, builder: (_) => const _GlassWeatherDialog());
}

class _GlassWeatherDialog extends StatefulWidget {
  const _GlassWeatherDialog();

  @override
  State<_GlassWeatherDialog> createState() => _GlassWeatherDialogState();
}

class _GlassWeatherDialogState extends State<_GlassWeatherDialog> {
  late final TextEditingController _controller;
  late String _unit;

  @override
  void initState() {
    super.initState();
    final service = context.read<GlassWeatherService>();
    _controller = TextEditingController(text: service.city);
    _unit = service.unit;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final service = context.read<GlassWeatherService>();
    if (_unit != service.unit) await service.setUnit(_unit);
    await service.setCity(_controller.text);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Weather'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('City (only the city name is sent to Open-Meteo to look up the forecast)'),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(hintText: 'e.g. Toronto', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'celsius', label: Text('°C')),
                ButtonSegment(value: 'fahrenheit', label: Text('°F')),
              ],
              selected: {_unit},
              onSelectionChanged: (s) => setState(() => _unit = s.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
