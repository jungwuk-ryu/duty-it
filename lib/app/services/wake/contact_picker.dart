import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:flutter/services.dart';

/// The phone's own contacts, where a person picks one. The app gets that
/// number and sees none of the others, so it asks for no permission.
class ContactPicker {
  const ContactPicker();

  static const _channel = MethodChannel('com.dutyit.app/contacts');

  /// Null when they left without picking. Throws where the phone has nothing
  /// to pick from.
  Future<WakeContact?> pick() async {
    final picked = await _channel.invokeMapMethod<String, String>('pick');
    final number = picked?['number']?.trim() ?? '';
    if (number.isEmpty) return null;
    final name = picked!['name']?.trim() ?? '';
    return WakeContact(name: name.isEmpty ? null : name, number: number);
  }
}
