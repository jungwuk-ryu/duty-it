import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:get/get_rx/src/rx_types/rx_types.dart';
import 'package:get/get_rx/src/rx_workers/rx_workers.dart';

class AppSetting<T> {
  final String key;
  final LocalBox box;
  final T defaultValue;
  late final Rx<T> rxValue;

  AppSetting({required this.key, required this.box, required this.defaultValue}) {
    rxValue = defaultValue.obs;

    var tempValue = box.read(key);
    final storedValue = _readStoredValue(tempValue);
    if (storedValue != null) {
      value = storedValue;
    } else if (tempValue != null) {
      box.remove(key);
    }

    debounce(rxValue, (v) {
      box.write(key, v);
    }, time: Duration(milliseconds: 100));
  }
  
  T get value => rxValue.value;
  set value(T v) => rxValue(v);

  T? _readStoredValue(dynamic storedValue) {
    if (storedValue is T) return storedValue;
    return null;
  }
}
