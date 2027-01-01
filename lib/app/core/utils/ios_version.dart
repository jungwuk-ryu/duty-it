/// The number people know an iPhone's system by, from what it calls itself:
/// "Version 18.2 (Build 22C152)". Newer than 17 where it cannot be read.
int iosVersionOf(String text) =>
    int.tryParse(RegExp(r'\d+').firstMatch(text)?.group(0) ?? '') ?? 18;
