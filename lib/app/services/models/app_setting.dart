import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:get/get_rx/src/rx_types/rx_types.dart';

class AppSetting<T> {
  final String key;
  final LocalBox box;
  final T defaultValue;
  late final Rx<T> rxValue;

  AppSetting({
    required this.key,
    required this.box,
    required this.defaultValue,
  }) {
    // An older app may not understand the saved format. Leave it intact
    // until the person actually changes the setting.
    final saved = box.read<Object?>(key);
    rxValue = Rx<T>(saved is T ? saved : defaultValue);
    // A logout can recreate the service immediately after a change.
    rxValue.listen((value) => box.write(key, value));
  }

  T get value => rxValue.value;
  set value(T v) => rxValue.value = v;
}
