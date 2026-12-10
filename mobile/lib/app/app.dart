import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_controller.dart';
import 'router.dart';
import 'theme/app_theme.dart';

class PontoCegoApp extends ConsumerWidget {
  const PontoCegoApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(
      appControllerProvider.select((app) => app.preferences),
    );
    final systemHighContrast = MediaQuery.highContrastOf(context);
    return MaterialApp.router(
      title: 'Ponto Cego',
      debugShowCheckedModeBanner: false,
      theme: appTheme(
        highContrast: preferences.highContrast || systemHighContrast,
      ),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final currentScale = media.textScaler.scale(1.0);
        final effectiveScaler = preferences.largeText && currentScale < 1.25
            ? const TextScaler.linear(1.25)
            : media.textScaler;
        return MediaQuery(
          data: media.copyWith(
            textScaler: effectiveScaler,
            disableAnimations:
                media.disableAnimations || preferences.reduceMotion,
          ),
          child: child!,
        );
      },
    );
  }
}
