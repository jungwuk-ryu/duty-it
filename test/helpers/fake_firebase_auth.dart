import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _FirebaseUser extends Fake implements User {
  _FirebaseUser(this.uid, String? provider)
    : providerData = [if (provider != null) _Provider(provider)];
  @override
  final String uid;
  @override
  final List<UserInfo> providerData;
}

class _Provider extends Fake implements UserInfo {
  _Provider(this.providerId);
  @override
  final String providerId;
}

class FakeFirebaseAuth extends Fake implements FirebaseAuth {
  final changes = StreamController<User?>.broadcast(sync: true);
  @override
  User? currentUser;
  void signInAs(String? uid, {String? provider}) {
    currentUser = uid == null ? null : _FirebaseUser(uid, provider);
    changes.add(currentUser);
  }

  @override
  Stream<User?> authStateChanges() => changes.stream;
}
