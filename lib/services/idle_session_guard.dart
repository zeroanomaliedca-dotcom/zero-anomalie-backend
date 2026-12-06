
import 'dart:async';

import 'package:flutter/material.dart';

import 'api_service.dart';

class IdleSessionGuard extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget Function() loginPageBuilder;

  const IdleSessionGuard({
    super.key,
    required this.child,
    required this.navigatorKey,
    required this.loginPageBuilder,
  });

  @override
  State<IdleSessionGuard> createState() => _IdleSessionGuardState();
}

class _IdleSessionGuardState extends State<IdleSessionGuard> {
  static const Duration _idleDuration = Duration(seconds: 60);

  Timer? _idleTimer;
  bool _isLoggingOut = false;

  @override
  void initState() {
    super.initState();
    _resetTimer();
  }

  void _resetTimer() {
    if (_isLoggingOut || !mounted) return;

    _idleTimer?.cancel();

    _idleTimer = Timer(_idleDuration, _checkSession);
  }

  Future<void> _checkSession() async {
    if (_isLoggingOut || !mounted) return;

    try {
      final token = await ApiService.getToken();

      if (!mounted) return;

      // Aucun utilisateur connecté : on relance le compteur.
      if (token == null || token.isEmpty) {
        _resetTimer();
        return;
      }

      _isLoggingOut = true;
      _idleTimer?.cancel();

      // Déconnexion et suppression du jeton.
      await ApiService.logout();

      if (!mounted) return;

      // Retour à la page de connexion.
      widget.navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => widget.loginPageBuilder(),
        ),
        (route) => false,
      );
    } catch (error) {
      debugPrint('Erreur de déconnexion automatique : $error');
    } finally {
      _isLoggingOut = false;

      if (mounted) {
        _resetTimer();
      }
    }
  }

  void _onPointerEvent(PointerEvent event) {
    _resetTimer();
  }

  KeyEventResult _onKeyEvent(
    FocusNode node,
    KeyEvent event,
  ) {
    _resetTimer();
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _onKeyEvent,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointerEvent,
        onPointerMove: _onPointerEvent,
        onPointerSignal: _onPointerEvent,
        onPointerHover: _onPointerEvent,
        child: widget.child,
      ),
    );
  }
}
