import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../../../services/library_lock.dart';
import '../../../theme/app_theme.dart';

/// Asks for the All Songs password, or lets the user choose one the first time.
/// True when the page may be opened.
Future<bool> unlockLibrary(BuildContext context) async {
  final hasPassword = await LibraryLock.hasPassword();
  if (!context.mounted) return false;
  return await showDialog<bool>(
          context: context, builder: (_) => _LibraryLockDialog(isChoosing: !hasPassword)) ??
      false;
}

class _LibraryLockDialog extends StatefulWidget {
  final bool isChoosing;
  const _LibraryLockDialog({required this.isChoosing});

  @override
  State<_LibraryLockDialog> createState() => _LibraryLockDialogState();
}

class _LibraryLockDialogState extends State<_LibraryLockDialog> {
  final _password = TextEditingController();
  late bool _isChoosing = widget.isChoosing;
  bool _isBusy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isBusy) return;
    final password = _password.text;
    if (_isChoosing && password.length < LibraryLock.minLength) {
      setState(() => _error = 'Use at least ${LibraryLock.minLength} characters');
      return;
    }
    setState(() {
      _isBusy = true;
      _error = null;
    });
    var isUnlocked = true;
    if (_isChoosing) {
      await LibraryLock.setPassword(password);
    } else {
      isUnlocked = await LibraryLock.isCorrect(password);
    }
    if (!mounted) return;
    if (isUnlocked) {
      Navigator.pop(context, true);
      return;
    }
    _password.clear();
    setState(() {
      _isBusy = false;
      _error = 'Wrong password';
    });
  }

  /// A new password can be chosen after Windows confirmed it's the owner of this PC.
  Future<void> _forgotPassword() async {
    var isOwner = false;
    try {
      isOwner = await LocalAuthentication()
          .authenticate(localizedReason: 'Confirm it\'s you, to choose a new All Songs password');
    } catch (e) {
      debugPrint('[Lock] Windows Hello: $e');
      if (mounted) setState(() => _error = 'Set up a PIN in Windows settings (Sign-in options) first');
      return;
    }
    if (!mounted || !isOwner) return;
    _password.clear();
    setState(() {
      _isChoosing = true;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.lock_outline, color: SpotifyColors.green, size: 22),
          const SizedBox(width: 10),
          Text('Protected Library', style: SpotifyFonts.bold(color: Colors.white, fontSize: 18)),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isChoosing
                  ? "Choose a password for All Songs on this PC. You'll need it each time you open the page."
                  : 'Enter your password to open All Songs:',
              style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 13),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              autofocus: true,
              obscureText: true,
              cursorColor: SpotifyColors.green,
              style: SpotifyFonts.regular(color: Colors.white, fontSize: 14),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: _isChoosing ? 'New password' : 'Password',
                hintStyle: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
                errorText: _error,
                errorMaxLines: 2,
              ),
            ),
            if (!_isChoosing)
              TextButton(
                onPressed: _isBusy ? null : _forgotPassword,
                child: Text('Forgot password?', style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('Cancel', style: SpotifyFonts.bold(color: SpotifyColors.lightGrey, fontSize: 13)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: SpotifyColors.green, foregroundColor: Colors.black, shape: const StadiumBorder()),
          onPressed: _isBusy ? null : _submit,
          child: Text(_isChoosing ? 'Save' : 'Unlock', style: SpotifyFonts.bold(color: Colors.black, fontSize: 13)),
        ),
      ],
    );
  }
}
