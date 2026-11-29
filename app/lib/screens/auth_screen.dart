import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _referral = TextEditingController();

  bool _isSignup = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _notice;
  int? _sectionId;
  List<Section> _sections = [];
  bool _loadingSections = true;

  @override
  void initState() {
    super.initState();
    _loadSections();
  }

  Future<void> _loadSections() async {
    setState(() => _loadingSections = true);
    try {
      final rows = await Supabase.instance.client.from('sections').select().order('id');
      if (!mounted) return;
      setState(() {
        _sections = rows.map((r) => Section.fromMap(r)).toList();
        _loadingSections = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingSections = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _referral.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _notice = null;
    });

    if (_email.text.trim().isEmpty || !_email.text.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (_password.text.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (_isSignup && _name.text.trim().isEmpty) {
      setState(() => _error = 'Tell us your name so your section can find you.');
      return;
    }
    if (_isSignup && _sectionId == null) {
      setState(() => _error = 'Pick your section to join its timetable and chat.');
      return;
    }

    setState(() => _busy = true);
    final state = HiveScope.of(context);
    final error = _isSignup
        ? await state.signUp(
            name: _name.text,
            email: _email.text,
            password: _password.text,
            sectionId: _sectionId,
            referralCode: _referral.text,
          )
        : await state.signIn(_email.text, _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error != null && error.startsWith('Almost there')) {
        _notice = error;
        _error = null;
      }
    });
  }

  Future<void> _pickSection() async {
    if (_sections.isEmpty) {
      await _loadSections();
    }
    if (!mounted || _sections.isEmpty) {
      showToast(context, 'Could not load sections. Check your connection.', isError: true);
      return;
    }
    await showHiveSheet(context, _SectionPicker(
      sections: _sections,
      selected: _sectionId,
      onPick: (id) {
        setState(() => _sectionId = id);
        Navigator.of(context).pop();
      },
    ));
  }

  @override
  Widget build(BuildContext context) {
    final selected = _sections.where((s) => s.id == _sectionId).toList();
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF171233), Hive.bg, Hive.bg],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.45, 1],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _BrandMark(),
                const SizedBox(height: 26),
                Text(
                  _isSignup ? 'Join your section' : 'Welcome back',
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _isSignup
                      ? 'One account for your timetable, alarms, exams and class chat.'
                      : 'Pick up where you left off — your alarms are waiting.',
                  style: const TextStyle(color: Hive.muted, fontSize: 14, height: 1.5),
                ),
                const SizedBox(height: 24),
                _ModeToggle(
                  isSignup: _isSignup,
                  onChanged: (value) => setState(() {
                    _isSignup = value;
                    _error = null;
                    _notice = null;
                  }),
                ),
                const SizedBox(height: 22),
                if (_isSignup) ...[
                  _Field(
                    controller: _name,
                    hint: 'Full name',
                    icon: Icons.person_outline,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
                ],
                _Field(
                  controller: _email,
                  hint: 'College email',
                  icon: Icons.mail_outline,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 12),
                _Field(
                  controller: _password,
                  hint: 'Password',
                  icon: Icons.lock_outline,
                  obscure: _obscure,
                  trailing: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 19,
                      color: Hive.muted,
                    ),
                  ),
                ),
                if (_isSignup) ...[
                  const SizedBox(height: 12),
                  _PickerField(
                    label: selected.isEmpty
                        ? (_loadingSections ? 'Loading sections…' : 'Choose your section')
                        : selected.first.name,
                    icon: Icons.school_outlined,
                    onTap: _pickSection,
                  ),
                  const SizedBox(height: 12),
                  _Field(
                    controller: _referral,
                    hint: 'Referral code (optional)',
                    icon: Icons.card_giftcard,
                    textCapitalization: TextCapitalization.characters,
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  _Banner(message: _error!, isError: true),
                ],
                if (_notice != null) ...[
                  const SizedBox(height: 16),
                  _Banner(message: _notice!, isError: false),
                ],
                const SizedBox(height: 22),
                ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(_isSignup ? 'Create my account' : 'Sign in'),
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _isSignup = !_isSignup;
                              _error = null;
                              _notice = null;
                            }),
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(color: Hive.muted, fontSize: 13.5),
                        children: [
                          TextSpan(
                            text: _isSignup
                                ? 'Already have an account?  '
                                : 'New to StudyHive?  ',
                          ),
                          TextSpan(
                            text: _isSignup ? 'Sign in' : 'Create account',
                            style: const TextStyle(
                              color: Hive.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_isSignup)
                  const Center(
                    child: Text(
                      'Invite a friend later from your profile — you both earn 100 points.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Hive.muted, fontSize: 11.5, height: 1.5),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: Hive.gradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Hive.primary.withValues(alpha: 0.45),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(Icons.hexagon_rounded, color: Colors.white, size: 24),
        ),
        const SizedBox(width: 12),
        const Text(
          'StudyHive',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
        ),
      ],
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.isSignup, required this.onChanged});

  final bool isSignup;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Hive.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Hive.line),
      ),
      child: Row(
        children: [
          _tab('Sign in', !isSignup, () => onChanged(false)),
          _tab('Create account', isSignup, () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _tab(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? Hive.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : Hive.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.trailing,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscure;
  final Widget? trailing;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 19, color: Hive.muted),
        suffixIcon: trailing,
      ),
    );
  }
}

class _PickerField extends StatelessWidget {
  const _PickerField({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 17),
        decoration: BoxDecoration(
          color: Hive.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Hive.line),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19, color: Hive.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  color: label.startsWith('Choose') || label.startsWith('Loading')
                      ? Hive.muted
                      : Hive.text,
                ),
              ),
            ),
            const Icon(Icons.expand_more, size: 20, color: Hive.muted),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? Hive.danger : Hive.mint;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(isError ? Icons.error_outline : Icons.mark_email_read_outlined,
              size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionPicker extends StatelessWidget {
  const _SectionPicker({
    required this.sections,
    required this.selected,
    required this.onPick,
  });

  final List<Section> sections;
  final int? selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Hive.line,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Your section',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'You will share the timetable, exams and chat with this group.',
              style: TextStyle(color: Hive.muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: sections.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final s = sections[i];
                  final active = s.id == selected;
                  return GestureDetector(
                    onTap: () => onPick(s.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                      decoration: BoxDecoration(
                        color: active ? Hive.primarySoft : Hive.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: active ? Hive.primary : Hive.line,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (active)
                            const Icon(Icons.check_circle, color: Hive.primary, size: 20),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
