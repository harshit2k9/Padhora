import 'package:flutter/material.dart';

import '../theme.dart';
import 'auth_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.onFinish});

  /// Called when the student taps "Get started"; the root gate then shows
  /// the auth screen instead of pushing a second route.
  final VoidCallback? onFinish;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  static const _slides = [
    (
      icon: Icons.alarm_on_rounded,
      color: Hive.primary,
      title: 'Plan it once.\nYou get the alarm.',
      body:
          'Add your subjects and topics to the weekly timetable and StudyHive sets the alarm for you — 30 minutes before class, right on time for study blocks.',
    ),
    (
      icon: Icons.emoji_events_rounded,
      color: Hive.gold,
      title: 'Show up.\nEarn points.',
      body:
          'Tick off what you finish, mark attendance every day and watch your rank climb. Invite a classmate and you both get 100 points.',
    ),
    (
      icon: Icons.groups_rounded,
      color: Hive.mint,
      title: 'One section,\none place.',
      body:
          'Chat with your section, swap notes, see exam dates and get deadlines at 24, 12 and 6 hours before they close.',
    ),
  ];

  void _next() {
    if (_index == _slides.length - 1) {
      _finish();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _finish() {
    if (widget.onFinish != null) {
      widget.onFinish!();
      return;
    }
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const AuthScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_index];
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF171233), Hive.bg],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 16, 0),
                  child: TextButton(
                    onPressed: _finish,
                    child: const Text(
                      'Skip',
                      style: TextStyle(color: Hive.muted, fontSize: 14),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) {
                    final s = _slides[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Orbit(icon: s.icon, color: s.color),
                          const SizedBox(height: 44),
                          Text(
                            s.title,
                            style: const TextStyle(
                              fontSize: 34,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            s.body,
                            style: const TextStyle(
                              color: Hive.muted,
                              fontSize: 15,
                              height: 1.6,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < _slides.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            margin: const EdgeInsets.only(right: 6),
                            height: 6,
                            width: i == _index ? 26 : 6,
                            decoration: BoxDecoration(
                              color: i == _index ? Hive.primary : Hive.line,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        const Spacer(),
                        Text(
                          '${_index + 1}/${_slides.length}',
                          style: const TextStyle(color: Hive.muted, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _next,
                        child: Text(
                          _index == _slides.length - 1 ? 'Get started' : 'Continue',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_outline, size: 12, color: Hive.muted),
                        const SizedBox(width: 6),
                        Text(
                          'Built for ${slide.title.split('\n').first.toLowerCase()} students',
                          style: const TextStyle(color: Hive.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Orbit extends StatelessWidget {
  const _Orbit({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      height: 190,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 190,
            height: 190,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.16)),
            ),
          ),
          Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.28)),
            ),
          ),
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [color, color.withValues(alpha: 0.55)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.45),
                  blurRadius: 34,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Icon(icon, size: 40, color: Colors.white),
          ),
          Positioned(
            top: 22,
            right: 34,
            child: _dot(color, 10),
          ),
          Positioned(
            bottom: 30,
            left: 26,
            child: _dot(color, 7),
          ),
          Positioned(
            bottom: 54,
            right: 22,
            child: _dot(color, 5),
          ),
        ],
      ),
    );
  }

  Widget _dot(Color color, double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.7),
          shape: BoxShape.circle,
        ),
      );
}
