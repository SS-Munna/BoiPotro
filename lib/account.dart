import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'commerce.dart';
import 'management.dart';
import 'privacy.dart';
import 'store.dart';
import 'validators.dart';
import 'adda.dart';
import 'book_page.dart';
import 'staff_tools.dart';
import 'wishlist.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.store, this.onAuthenticated});

  final Store store;
  final VoidCallback? onAuthenticated;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: store.auth.authStateChanges(),
    initialData: store.auth.currentUser,
    builder: (context, snapshot) {
      final user = snapshot.data;
      if (user == null) {
        return _LoginForm(store: store, onAuthenticated: onAuthenticated);
      }
      return _SignedInAccount(store: store, user: user);
    },
  );
}

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Account'),
      foregroundColor: Colors.white,
      backgroundColor: green,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    body: _LoginForm(
      store: store,
      onAuthenticated: () => Navigator.of(context).pop(true),
    ),
  );
}

class _LoginForm extends StatefulWidget {
  const _LoginForm({required this.store, this.onAuthenticated});

  final Store store;
  final VoidCallback? onAuthenticated;

  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _passwordVisible = false;
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_working || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _working = true;
      _error = null;
    });
    final complete = widget.onAuthenticated;
    try {
      final value = _email.text.trim();
      await widget.store.auth.signInWithEmailAndPassword(
        email: widget.store.demo && value.toLowerCase() == 'admin'
            ? 'admin@gmail.com'
            : value,
        password: _password.text,
      );
      complete?.call();
    } catch (error) {
      if (mounted) setState(() => _error = _actionError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _register() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _RegisterScreen(store: widget.store)),
    );
    if (mounted && created == true) widget.onAuthenticated?.call();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final photoHeight = (constraints.maxWidth * 0.392).clamp(126.0, 250.0);
      return SingleChildScrollView(
        child: Stack(
          children: [
            Image.asset(
              'assets/login-open-book.png',
              width: constraints.maxWidth,
              height: photoHeight + 20,
              fit: BoxFit.cover,
              alignment: const Alignment(0, 0.72),
              excludeFromSemantics: true,
            ),
            Padding(
              padding: EdgeInsets.only(top: photoHeight),
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(23, 22, 23, 22),
                      child: Form(
                        key: _form,
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Welcome back',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  height: 1.1,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                widget.store.onlineDemo
                                    ? 'Log in to your Boi Potro account.'
                                    : 'Log in to buy e-books and open your library.',
                                style: const TextStyle(color: muted),
                              ),
                              const SizedBox(height: 23),
                              _LabelledField(
                                label: widget.store.demo
                                    ? 'Email or username'
                                    : 'Email address',
                                hint: 'you@example.com',
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.username],
                                validator: (value) {
                                  final entry = (value ?? '').trim();
                                  return widget.store.demo &&
                                          entry.toLowerCase() == 'admin'
                                      ? null
                                      : _validateEmail(entry);
                                },
                              ),
                              const SizedBox(height: 17),
                              _LabelledField(
                                label: 'Password',
                                hint: 'Enter your password',
                                controller: _password,
                                obscureText: !_passwordVisible,
                                autofillHints: const [AutofillHints.password],
                                validator: _required,
                                onFieldSubmitted: (_) => _signIn(),
                                suffixIcon: IconButton(
                                  tooltip: _passwordVisible
                                      ? 'Hide password'
                                      : 'Show password',
                                  onPressed: () => setState(
                                    () => _passwordVisible = !_passwordVisible,
                                  ),
                                  icon: Icon(
                                    _passwordVisible
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    color: muted,
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _working
                                      ? null
                                      : () => Navigator.of(context).push<void>(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                _ResetPasswordScreen(
                                                  store: widget.store,
                                                  initialEmail: _email.text
                                                      .trim(),
                                                ),
                                          ),
                                        ),
                                  child: const Text('Forgot password?'),
                                ),
                              ),
                              if (_error case final error?) _FormError(error),
                              FilledButton(
                                onPressed: _working ? null : _signIn,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Center(
                                      child: Text(
                                        _working ? 'Logging in…' : 'Log in',
                                      ),
                                    ),
                                    if (!_working)
                                      const Align(
                                        alignment: Alignment.centerRight,
                                        child: Icon(
                                          Icons.arrow_forward,
                                          size: 19,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                alignment: WrapAlignment.center,
                                children: [
                                  const Text(
                                    'New here?',
                                    style: TextStyle(color: muted),
                                  ),
                                  TextButton(
                                    onPressed: _working ? null : _register,
                                    child: const Text('Create an account'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _RegisterScreen extends StatefulWidget {
  const _RegisterScreen({required this.store});

  final Store store;

  @override
  State<_RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<_RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _motivation = TextEditingController();
  bool _staff = false;
  String? _saving;
  String? _error;

  bool get _waiting => _saving != null;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _motivation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_waiting || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = 'Creating account…';
      _error = null;
    });
    try {
      final current = widget.store.auth.currentUser;
      final user =
          current ??
          (await widget.store.auth.createUserWithEmailAndPassword(
            email: _email.text.trim(),
            password: _password.text,
          )).user!;
      if (mounted) setState(() => _saving = 'Saving profile…');
      final name = _name.text.trim();
      await user.updateDisplayName(name);
      await widget.store.db.collection('users').doc(user.uid).set({
        'displayName': name,
        'locale': 'English',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (_staff) {
        if (mounted) setState(() => _saving = 'Submitting application…');
        await widget.store.call('applyStaff', {
          'motivation': _motivation.text.trim(),
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _staff
                ? 'Staff application submitted for approval.'
                : 'Your account is ready.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = _actionError(error));
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) => _AccountPage(
    title: 'Create an account',
    child: Form(
      key: _form,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _LabelledField(
              label: 'Display name',
              controller: _name,
              validator: (value) => Validate.displayName(value),
              maxLength: 70,
              autofillHints: const [AutofillHints.name],
            ),
            const SizedBox(height: 15),
            _LabelledField(
              label: 'Email address',
              controller: _email,
              validator: _validateEmail,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
            ),
            const SizedBox(height: 15),
            _LabelledField(
              label: 'Password',
              hint: '8+ characters with a letter and a number',
              controller: _password,
              obscureText: true,
              validator: _validateNewPassword,
              autofillHints: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _staff,
              onChanged: _waiting
                  ? null
                  : (value) => setState(() => _staff = value),
              title: const Text('Apply for staff access'),
              subtitle: const Text(
                'The administrator reviews staff applications.',
              ),
            ),
            if (_staff) ...[
              const SizedBox(height: 8),
              _LabelledField(
                label: 'Why would you like to join?',
                controller: _motivation,
                validator: _validateMotivation,
                lines: 3,
                maxLength: 800,
              ),
            ],
            const SizedBox(height: 16),
            if (_error case final error?) _FormError(error),
            FilledButton(
              onPressed: _waiting ? null : _submit,
              child: Text(_saving ?? 'Create account'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ResetPasswordScreen extends StatefulWidget {
  const _ResetPasswordScreen({required this.store, required this.initialEmail});

  final Store store;
  final String initialEmail;

  @override
  State<_ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<_ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _email;
  bool _waiting = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(
      text: widget.initialEmail.contains('@') ? widget.initialEmail : '',
    );
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _waiting = true;
      _error = null;
    });
    try {
      await widget.store.auth.sendPasswordResetEmail(email: _email.text.trim());
      if (mounted) setState(() => _sent = true);
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() {
          if (error.code == 'user-not-found') {
            _sent = true;
          } else {
            _error = _authError(error);
          }
        });
      }
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AccountPage(
    title: 'Reset password',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _sent
                ? widget.store.demo
                      ? 'If that account exists, its reset link is available in the Firebase Auth emulator log.'
                      : 'If that account exists, check your email for a reset link.'
                : 'Enter the email address you use for Boi Potro.',
          ),
          if (!_sent) ...[
            const SizedBox(height: 18),
            _LabelledField(
              label: 'Email address',
              controller: _email,
              validator: _validateEmail,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
            ),
            const SizedBox(height: 18),
            if (_error case final error?) _FormError(error),
            FilledButton(
              onPressed: _waiting ? null : _submit,
              child: Text(_waiting ? 'Sending…' : 'Send reset link'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _SignedInAccount extends StatelessWidget {
  const _SignedInAccount({required this.store, required this.user});
  final Store store;
  final User user;

  @override
  Widget build(BuildContext context) {
    Future<bool> signIn() async =>
        store.auth.currentUser != null ||
        await Navigator.of(context).push<bool>(
              MaterialPageRoute(builder: (_) => LoginScreen(store: store)),
            ) ==
            true;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: store.db.collection('users').doc(user.uid).snapshots(),
      builder: (context, profile) => StreamBuilder<String>(
        stream: store.role(user.uid),
        builder: (context, access) =>
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: store.db
                  .collection('staffApplications')
                  .doc(user.uid)
                  .snapshots(),
              builder: (context, application) {
                final role = access.data;
                final status = application.data?.data()?['status'] as String?;
                final manage = role == 'admin' || role == 'staff';
                final name =
                    profile.data?.data()?['displayName'] as String? ??
                    user.displayName ??
                    'Your account';
                Widget tile(IconData icon, String label, Widget page) =>
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Icon(icon, color: deepGreen),
                      title: Text(label),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _open(context, page),
                    );
                Widget section(String title) => Padding(
                  padding: const EdgeInsets.only(top: 22, bottom: 4),
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800, color: ink),
                  ),
                );
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: charcoal,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.account_circle_outlined,
                              size: 36,
                              color: Colors.white,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 27,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            if (user.email case final email?)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(
                                  email,
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            const SizedBox(height: 14),
                            Text(
                              switch (role) {
                                'admin' => 'Administrator',
                                'staff' => 'Approved catalogue staff',
                                'customer' => 'Customer account',
                                _ =>
                                  access.hasError
                                      ? 'Role unavailable'
                                      : 'Checking account role…',
                              },
                              style: const TextStyle(
                                color: marigold,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    section('Shopping and reading'),
                    tile(
                      Icons.receipt_long_outlined,
                      'My orders',
                      OrdersScreen(store: store, requireSignIn: signIn),
                    ),
                    tile(
                      Icons.shopping_bag_outlined,
                      'Bag',
                      PrintCartScreen(store: store, requireSignIn: signIn),
                    ),
                    tile(
                      Icons.favorite_border,
                      'Wishlist',
                      WishlistScreen(
                        store: store,
                        requireSignIn: signIn,
                        openBook: (book) =>
                            _openBookPage(context, store, book, signIn),
                      ),
                    ),
                    tile(
                      Icons.recycling,
                      'Sell-back requests and store credit',
                      MyBuybacksScreen(store: store),
                    ),
                    tile(
                      Icons.auto_stories_outlined,
                      'My Library',
                      Scaffold(
                        appBar: AppBar(title: const Text('My Library')),
                        body: LibraryScreen(
                          store: store,
                          requireSignIn: signIn,
                        ),
                      ),
                    ),
                    const Divider(),
                    if (manage) ...[
                      section('Store management'),
                      tile(
                        Icons.storefront_outlined,
                        'Staff tools · stock, offers, campaigns',
                        StaffToolsScreen(store: store),
                      ),
                      if (role == 'admin')
                        tile(
                          Icons.admin_panel_settings_outlined,
                          'Admin dashboard',
                          AdminDashboardScreen(store: store),
                        ),
                      tile(
                        Icons.library_books_outlined,
                        'Manage catalogue',
                        ManageCatalogueScreen(store: store),
                      ),
                      tile(
                        Icons.local_shipping_outlined,
                        'Process print orders',
                        StaffOrdersScreen(store: store),
                      ),
                      const Divider(),
                    ],
                    section('Account'),
                    tile(
                      Icons.manage_accounts_outlined,
                      'Profile and settings',
                      SettingsScreen(store: store),
                    ),
                    if (!manage && status != null)
                      _StaffStatus(store: store, status: status),
                    if (role == 'customer' &&
                        !application.hasError &&
                        application.hasData &&
                        (status == null ||
                            status == 'withdrawn' ||
                            status == 'rejected'))
                      tile(
                        Icons.badge_outlined,
                        'Apply for staff access',
                        _StaffApplicationScreen(store: store),
                      ),
                    if (access.hasError ||
                        application.hasError ||
                        profile.hasError)
                      Text(
                        displayError(
                          access.error ?? application.error ?? profile.error!,
                        ),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: const Icon(Icons.logout),
                      title: const Text('Sign out'),
                      onTap: () async {
                        try {
                          await store.auth.signOut();
                        } catch (error) {
                          if (context.mounted) {
                            _notice(context, _actionError(error));
                          }
                        }
                      },
                    ),
                  ],
                );
              },
            ),
      ),
    );
  }
}

class _StaffStatus extends StatelessWidget {
  const _StaffStatus({required this.store, required this.status});

  final Store store;
  final String status;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: paleGreen,
      borderRadius: BorderRadius.circular(12),
    ),
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            status == 'pending'
                ? 'Staff application pending approval'
                : 'Staff application ${status.toLowerCase()}',
            style: const TextStyle(color: deepGreen),
          ),
        ),
        if (status == 'pending')
          TextButton(
            onPressed: () async {
              try {
                await store.call('withdrawStaff');
              } catch (error) {
                if (context.mounted) _notice(context, _actionError(error));
              }
            },
            child: const Text('Withdraw'),
          ),
      ],
    ),
  );
}

class _StaffApplicationScreen extends StatefulWidget {
  const _StaffApplicationScreen({required this.store});

  final Store store;

  @override
  State<_StaffApplicationScreen> createState() =>
      _StaffApplicationScreenState();
}

class _StaffApplicationScreenState extends State<_StaffApplicationScreen> {
  final _form = GlobalKey<FormState>();
  final _motivation = TextEditingController();
  bool _waiting = false;
  String? _error;

  @override
  void dispose() {
    _motivation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _waiting = true);
    try {
      await widget.store.call('applyStaff', {
        'motivation': _motivation.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = _actionError(error));
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AccountPage(
    title: 'Apply for staff access',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Your request will be sent to the administrator for review.',
          ),
          const SizedBox(height: 16),
          _LabelledField(
            label: 'Why would you like to join?',
            controller: _motivation,
            validator: _validateMotivation,
            lines: 3,
            maxLength: 800,
          ),
          const SizedBox(height: 16),
          if (_error case final error?) _FormError(error),
          FilledButton(
            onPressed: _waiting ? null : _submit,
            child: Text(_waiting ? 'Submitting…' : 'Submit application'),
          ),
        ],
      ),
    ),
  );
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: store.auth.authStateChanges(),
    initialData: store.auth.currentUser,
    builder: (context, snapshot) {
      final user = snapshot.data;
      return _AccountPage(
        title: 'Settings',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (user != null) ...[
              _ProfileForm(key: ValueKey(user.uid), store: store, user: user),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Account ID'),
                subtitle: SelectableText(user.uid),
                trailing: IconButton(
                  tooltip: 'Copy account ID',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: user.uid));
                    if (context.mounted) _notice(context, 'Account ID copied.');
                  },
                ),
              ),
              const SizedBox(height: 14),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    _open(context, _VerifyPasswordScreen(store: store)),
              ),
            ] else
              OutlinedButton(
                onPressed: () => _open(context, LoginScreen(store: store)),
                child: const Text('Log in to edit your profile'),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Privacy notice'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(
                context,
                _PolicyScreen(isPrivacy: true, onlineDemo: store.onlineDemo),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Terms and conditions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(
                context,
                _PolicyScreen(isPrivacy: false, onlineDemo: store.onlineDemo),
              ),
            ),
            if (user != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Download my data'),
                subtitle: const Text(
                  'Profile, orders, library and reading history as a JSON file.',
                ),
                trailing: const Icon(Icons.download_outlined),
                onTap: () async {
                  try {
                    final saved = await downloadMyData(store);
                    if (context.mounted && saved) {
                      _notice(context, 'Your data was saved.');
                    }
                  } catch (error) {
                    if (context.mounted) _notice(context, _actionError(error));
                  }
                },
              ),
            if (user != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Delete account',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final deleted = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _VerifyPasswordScreen(
                        store: store,
                        deleteAccount: true,
                      ),
                    ),
                  );
                  if (context.mounted && deleted == true) {
                    _notice(
                      context,
                      store.onlineDemo
                          ? 'Deletion requested. Your account is locked and will be removed within 30 days.'
                          : 'Your account was deleted.',
                    );
                  }
                },
              ),
          ],
        ),
      );
    },
  );
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({super.key, required this.store, required this.user});

  final Store store;
  final User user;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _phone = TextEditingController();
  bool _loading = true;
  bool _waiting = false;
  String _locale = 'English';
  String? _error;

  DocumentReference<Map<String, dynamic>> get _profile =>
      widget.store.db.collection('users').doc(widget.user.uid);

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.user.displayName);
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = (await _profile.get()).data();
      if (!mounted) return;
      _name.text = data?['displayName'] as String? ?? _name.text;
      _phone.text = data?['phone'] as String? ?? '';
      setState(
        () => _locale = data?['locale'] == 'Bangla' ? 'Bangla' : 'English',
      );
    } catch (error) {
      if (mounted) setState(() => _error = _actionError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _waiting = true;
      _error = null;
    });
    try {
      final name = _name.text.trim();
      await _profile.set({
        'displayName': name,
        'phone': Validate.bdMobile(_phone.text) ?? '',
        'locale': _locale,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await widget.user.updateDisplayName(name);
      if (mounted) _notice(context, 'Profile saved.');
    } catch (error) {
      if (mounted) setState(() => _error = _actionError(error));
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LinearProgressIndicator();
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Profile',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          _LabelledField(
            label: 'Display name',
            controller: _name,
            maxLength: 70,
            validator: (value) => Validate.displayName(value),
          ),
          const SizedBox(height: 15),
          _LabelledField(
            label: 'Phone number (optional)',
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: phoneInput,
            validator: Validate.optionalPhone,
          ),
          const SizedBox(height: 15),
          DropdownButtonFormField<String>(
            initialValue: _locale,
            decoration: const InputDecoration(labelText: 'Preferred language'),
            items: const [
              DropdownMenuItem(value: 'Bangla', child: Text('বাংলা / Bangla')),
              DropdownMenuItem(value: 'English', child: Text('English')),
            ],
            onChanged: _waiting
                ? null
                : (value) => setState(() => _locale = value ?? 'English'),
          ),
          const SizedBox(height: 16),
          if (_error case final error?) _FormError(error),
          FilledButton(
            onPressed: _waiting ? null : _save,
            child: Text(_waiting ? 'Saving…' : 'Save profile'),
          ),
        ],
      ),
    );
  }
}

class _VerifyPasswordScreen extends StatefulWidget {
  const _VerifyPasswordScreen({
    required this.store,
    this.deleteAccount = false,
  });

  final Store store;
  final bool deleteAccount;

  @override
  State<_VerifyPasswordScreen> createState() => _VerifyPasswordScreenState();
}

class _VerifyPasswordScreenState extends State<_VerifyPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _oldPassword = TextEditingController();
  final _newPassword = TextEditingController();
  bool _waiting = false;
  String? _error;

  @override
  void dispose() {
    _oldPassword.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _waiting = true;
      _error = null;
    });
    try {
      final user = widget.store.auth.currentUser;
      if (user == null || user.email == null) {
        throw StateError('Log in again to continue.');
      }
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: user.email!,
          password: _oldPassword.text,
        ),
      );
      if (widget.deleteAccount && widget.store.onlineDemo) {
        await requestHostedDeletion(widget.store, user);
        await widget.store.auth.signOut();
      } else if (widget.deleteAccount) {
        await user.getIdToken(true);
        await widget.store.call('deleteAccount');
        await widget.store.auth.signOut();
      } else {
        await user.updatePassword(_newPassword.text);
      }
      if (!mounted) return;
      if (!widget.deleteAccount) _notice(context, 'Password changed.');
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = _actionError(error));
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AccountPage(
    title: widget.deleteAccount ? 'Delete account' : 'Change password',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.deleteAccount) ...[
            Text(
              widget.store.onlineDemo
                  ? 'Your bookmarks, reading progress, cart and preferences are removed now and your account is locked. The store owner then deletes your profile and library, and removes your name, phone and address from past orders within 30 days. Order amounts are kept for the store’s records. Enter your password to confirm.'
                  : 'Deleting your account removes your profile, library access, bookmarks and reading progress. Enter your password to confirm this permanent change.',
            ),
            const SizedBox(height: 18),
          ],
          _LabelledField(
            label: 'Current password',
            controller: _oldPassword,
            obscureText: true,
            validator: _required,
            autofillHints: const [AutofillHints.password],
          ),
          if (!widget.deleteAccount) ...[
            const SizedBox(height: 16),
            _LabelledField(
              label: 'New password',
              hint: '8+ characters with a letter and a number',
              controller: _newPassword,
              obscureText: true,
              validator: _validateNewPassword,
              autofillHints: const [AutofillHints.newPassword],
            ),
          ],
          const SizedBox(height: 16),
          if (_error case final error?) _FormError(error),
          FilledButton(
            style: widget.deleteAccount
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                  )
                : null,
            onPressed: _waiting ? null : _submit,
            child: Text(
              _waiting
                  ? 'Saving…'
                  : widget.deleteAccount
                  ? 'Permanently delete account'
                  : 'Change password',
            ),
          ),
        ],
      ),
    ),
  );
}

class _PolicyScreen extends StatelessWidget {
  const _PolicyScreen({required this.isPrivacy, required this.onlineDemo});

  final bool isPrivacy, onlineDemo;

  @override
  Widget build(BuildContext context) => _AccountPage(
    title: isPrivacy ? 'Privacy notice' : 'Terms and conditions',
    child: Text(
      onlineDemo
          ? isPrivacy
                ? 'Your Boi Potro account stores your profile, orders, library and reading preferences in Firebase. Print orders share the delivery details you enter with store staff. The live reading assistant sends your question and relevant book details to the configured AI service. Use fictional delivery details for the university demo.'
                : 'Prices are in Bangladeshi taka. University demo orders are for practice. Simulated e-book purchases unlock the listed edition without charging money. Use My Library to continue reading on another device.'
          : isPrivacy
          ? 'Boi Potro stores account details and purchases with your library. Delivery requires a recipient name, phone and address. Reading preferences, bookmarks and positions are saved to your account. Approved staff can see the information needed to process print orders.\n\nWhen live AI is available and you ask for help, the configured AI service receives your query and relevant catalogue information. A report shares the response and your reason with the moderation team.\n\nUse fictional delivery details in the academic demo. Account deletion is available in Settings.'
          : 'Prices are in Bangladeshi taka. Cash on delivery applies to print orders. Academic demo orders do not trigger shipment. Simulated e-book purchases unlock reading access without charging money.\n\nE-books are for personal reading through My Library. AI responses may misinterpret a question or miss a suitable title. Use the report action to flag a response for review.',
    ),
  );
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class _LabelledField extends StatelessWidget {
  const _LabelledField({
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.validator,
    this.obscureText = false,
    this.suffixIcon,
    this.lines = 1,
    this.maxLength,
    this.autofillHints,
    this.onFieldSubmitted,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController controller;
  final List<TextInputFormatter>? inputFormatters;
  final String? hint;
  final TextInputType? keyboardType;
  final FormFieldValidator<String>? validator;
  final bool obscureText;
  final Widget? suffixIcon;
  final int lines;
  final int? maxLength;
  final List<String>? autofillHints;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Semantics(
        label: label,
        child: TextFormField(
          key: ValueKey('account-field-$label'),
          controller: controller,
          keyboardType: keyboardType,
          textInputAction: lines > 1
              ? TextInputAction.newline
              : onFieldSubmitted == null
              ? TextInputAction.next
              : TextInputAction.done,
          autofillHints: autofillHints,
          obscureText: obscureText,
          maxLines: lines,
          maxLength: maxLength,
          validator: validator,
          inputFormatters: inputFormatters,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onFieldSubmitted: onFieldSubmitted,
          decoration: InputDecoration(
            hintText: hint,
            suffixIcon: suffixIcon,
            counterText: '',
          ),
        ),
      ),
    ],
  );
}

class _FormError extends StatelessWidget {
  const _FormError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('account-form-error'),
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}

String? _required(String? value) =>
    (value ?? '').trim().isEmpty ? 'This field is required.' : null;

String? _validateEmail(String? value) => Validate.email(value);

String? _validateNewPassword(String? value) => Validate.newPassword(value);

String? _validateMotivation(String? value) =>
    Validate.text(value, label: 'Your reason', min: 20, max: 800);

String _actionError(Object error) =>
    error is FirebaseAuthException ? _authError(error) : displayError(error);

String _authError(FirebaseAuthException error) => switch (error.code) {
  'invalid-credential' ||
  'user-not-found' ||
  'wrong-password' => 'Check your email and password and try again.',
  'email-already-in-use' => 'An account already uses that email address.',
  'weak-password' => 'Choose a stronger password.',
  'network-request-failed' =>
    'Check your connection to Boi Potro and try again.',
  'too-many-requests' => 'Too many attempts. Wait a moment and try again.',
  'user-disabled' => 'This account has been suspended.',
  _ => displayError(error),
};

Future<void> _open(BuildContext context, Widget page) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

void _notice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

void _openBookPage(
  BuildContext context,
  Store store,
  Book book,
  Future<bool> Function() signIn,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => BookDetailScreen(
      store: store,
      book: book,
      requireSignIn: signIn,
      openBook: (other) => _openBookPage(context, store, other, signIn),
    ),
  ),
);
