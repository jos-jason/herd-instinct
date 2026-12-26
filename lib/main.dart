import 'package:flutter/material.dart';

import 'herd_service.dart';
import 'screens/herd_screen.dart';
import 'screens/join_screen.dart';
import 'theme.dart';

void main() => runApp(const HerdInstinctApp());

class HerdInstinctApp extends StatefulWidget {
  const HerdInstinctApp({super.key});
  @override
  State<HerdInstinctApp> createState() => _HerdInstinctAppState();
}

class _HerdInstinctAppState extends State<HerdInstinctApp> {
  final service = HerdService();

  @override
  void initState() {
    super.initState();
    service.loadRelayPrefs().then((_) => service.rejoinIfSaved());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Herd Instinct',
      debugShowCheckedModeBanner: false,
      theme: herdTheme(),
      home: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final inHerd =
              service.status != HerdStatus.idle &&
              service.status != HerdStatus.error;
          return inHerd
              ? HerdScreen(service: service)
              : JoinScreen(service: service);
        },
      ),
    );
  }
}
