import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config/app_router.dart';
import 'utils/vendedor_tema.dart';

void main() {
  runApp(const ProviderScope(child: AgipApp()));
}

class AgipApp extends ConsumerWidget {
  const AgipApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'VEPAGAS',
      debugShowCheckedModeBanner: false,
      theme: VendedorTema.tema(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
