// Pipeline probe: checks which Semantics wrappings expose a resource-id on Android.
import 'package:flutter/material.dart';

void main() => runApp(const ProbeApp());

class ProbeApp extends StatelessWidget {
  const ProbeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bug Syndicate',
      theme: ThemeData(fontFamily: 'PlusJakartaSans', colorSchemeSeed: const Color(0xFF1D4ED8)),
      home: Scaffold(
        appBar: AppBar(title: const Text('Probe')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Semantics(identifier: 'a-field', child: const TextField(decoration: InputDecoration(labelText: 'A plain'))),
            const SizedBox(height: 12),
            Semantics(identifier: 'b-field', container: true, child: const TextField(decoration: InputDecoration(labelText: 'B container'))),
            const SizedBox(height: 12),
            MergeSemantics(child: Semantics(identifier: 'c-field', child: const TextField(decoration: InputDecoration(labelText: 'C merged')))),
            const SizedBox(height: 12),
            const TextField(key: Key('d-field'), decoration: InputDecoration(labelText: 'D key only')),
            const SizedBox(height: 12),
            Semantics(identifier: 'e-button', child: FilledButton(onPressed: () {}, child: const Text('E plain'))),
            const SizedBox(height: 12),
            Semantics(identifier: 'f-button', container: true, child: FilledButton(onPressed: () {}, child: const Text('F container'))),
            const SizedBox(height: 12),
            MergeSemantics(child: Semantics(identifier: 'g-button', child: FilledButton(onPressed: () {}, child: const Text('G merged')))),
            const SizedBox(height: 12),
            Semantics(identifier: 'h-text', child: const Text('H text \$6,850.00')),
            const SizedBox(height: 12),
            Semantics(identifier: 'i-switch', child: Switch(value: true, onChanged: (_) {})),
            const SizedBox(height: 12),
            MergeSemantics(child: Semantics(identifier: 'j-check', child: CheckboxListTile(value: true, onChanged: (_) {}, title: const Text('J checkbox')))),
          ],
        ),
      ),
    );
  }
}
