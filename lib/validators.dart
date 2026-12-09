import 'package:flutter/services.dart';

/// Shared form validation. Every validator trims, rejects control characters
/// and enforces the same limits the Firestore rules and Cloud Functions use.
abstract final class Validate {
  static final _control = RegExp(
    r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]',
  );
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _name = RegExp(
    r"^[\p{L}\p{M}][\p{L}\p{M} .'\-]*$",
    unicode: true,
  );
  static final _email = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?)*\.[A-Za-z]{2,}$',
  );
  static final _display = RegExp(
    r"^[\p{L}\p{M}\p{N}][\p{L}\p{M}\p{N} .'_\-]*$",
    unicode: true,
  );
  static final _bdMobile = RegExp(r'^01[3-9]\d{8}$');

  /// Text that must be present, between [min] and [max] characters.
  static String? text(
    String? value, {
    required String label,
    int min = 1,
    int max = 500,
    bool needsLetters = false,
  }) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return '$label is required.';
    if (_control.hasMatch(text)) {
      return '$label contains characters that are not allowed.';
    }
    final length = text.runes.length;
    if (length < min) return '$label must be at least $min characters.';
    if (length > max) return '$label must be $max characters or fewer.';
    if (needsLetters && !_letter.hasMatch(text)) {
      return '$label must include letters.';
    }
    return null;
  }

  /// Optional text: empty is fine, otherwise the same checks as [text].
  static String? optionalText(
    String? value, {
    required String label,
    int max = 500,
  }) =>
      (value ?? '').trim().isEmpty ? null : text(value, label: label, max: max);

  /// A person's name in any script: letters, spaces, dots, apostrophes and hyphens.
  static String? personName(String? value, {String label = 'Name'}) {
    final problem = text(value, label: label, min: 2, max: 70);
    if (problem != null) return problem;
    return _name.hasMatch(value!.trim())
        ? null
        : '$label can use letters, spaces, dots, apostrophes and hyphens only.';
  }

  /// A display name: letters in any script, digits, spaces, dots,
  /// apostrophes, underscores and hyphens, with at least one letter.
  static String? displayName(String? value) {
    final problem = text(
      value,
      label: 'Display name',
      min: 2,
      max: 70,
      needsLetters: true,
    );
    if (problem != null) return problem;
    return _display.hasMatch(value!.trim())
        ? null
        : 'Display name can use letters, numbers, spaces, dots, apostrophes, underscores and hyphens.';
  }

  static String? email(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Email address is required.';
    if (text.length > 254 || !_email.hasMatch(text)) {
      return 'Enter a valid email address, like name@example.com.';
    }
    return null;
  }

  /// At least 8 characters with a letter and a number, as recommended for
  /// consumer accounts. Spaces at the ends are not allowed.
  static String? newPassword(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Password is required.';
    if (text.length < 8) return 'Use at least 8 characters.';
    if (text.length > 128) return 'Use 128 characters or fewer.';
    if (text.trim() != text) return 'Remove spaces at the start or end.';
    if (!RegExp(r'[A-Za-z]').hasMatch(text) || !RegExp(r'\d').hasMatch(text)) {
      return 'Include at least one letter and one number.';
    }
    return null;
  }

  static String? password(String? value) =>
      (value ?? '').isEmpty ? 'Password is required.' : null;

  /// Converts a Bangladeshi mobile number to 01XXXXXXXXX. Accepts Bangla
  /// digits, spaces, dashes, brackets and a +88 or 88 prefix. Returns null
  /// when it isn't a valid mobile number.
  static String? bdMobile(String? value) {
    var digits = (value ?? '')
        .trim()
        .replaceAllMapped(
          RegExp('[০-৯]'),
          (m) => '${m[0]!.codeUnitAt(0) - 0x09E6}',
        )
        .replaceAll(RegExp(r'[\s\-()]'), '');
    if (digits.startsWith('+88')) {
      digits = digits.substring(3);
    } else if (digits.startsWith('88') && digits.length == 13) {
      digits = digits.substring(2);
    }
    return _bdMobile.hasMatch(digits) ? digits : null;
  }

  static String? phone(String? value) => bdMobile(value) != null
      ? null
      : 'Enter a Bangladeshi mobile number, like 01712-345678.';

  static String? optionalPhone(String? value) =>
      (value ?? '').trim().isEmpty ? null : phone(value);

  static String? address(String? value) => text(
    value,
    label: 'Delivery address',
    min: 10,
    max: 250,
    needsLetters: true,
  );
}

/// Keeps phone fields to digits (English or Bangla), spaces, +, - and brackets.
final phoneInput = [
  FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯+\s()\-]')),
  LengthLimitingTextInputFormatter(20),
];

/// Whole numbers only, for stock counts.
final wholeNumberInput = [FilteringTextInputFormatter.digitsOnly];

/// Taka amounts: digits with at most one dot and two decimal places.
final takaInput = [
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
  TextInputFormatter.withFunction(
    (old, next) =>
        RegExp(r'^\d{0,6}(\.\d{0,2})?$').hasMatch(next.text) ? next : old,
  ),
];
