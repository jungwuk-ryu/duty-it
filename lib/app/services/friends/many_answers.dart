import 'dart:io';

import 'package:duty_it/app/api_client.dart';

/// What became of an answer that was given to many at once.
class ManyAnswers {
  ManyAnswers._(Iterable<int> ids) : left = {...ids};

  /// Sends the same answer for each of [ids], one after the other. It stops
  /// where the server cannot be reached, or once it [isOver].
  static Future<ManyAnswers> send(
    List<int> ids,
    Future<RequestResult<Object?>> Function(int id) send, {
    required bool Function() isOver,
  }) async {
    final answers = ManyAnswers._(ids);
    for (final id in ids) {
      final result = await send(id);
      if (isOver()) break;
      switch (result) {
        case RequestSuccess():
          answers.left.remove(id);
          answers.done++;
        case RequestFail(:final response, :final serverFail):
          final status = response?.statusCode;
          if (status == HttpStatus.conflict) {
            answers.reason = serverFail?.message;
          }
          // Nobody is there to take the others either.
          if (status == null || status == 0) return answers;
          // They took it back in the meantime.
          if (status == HttpStatus.notFound) answers.left.remove(id);
      }
    }
    return answers;
  }

  /// Those who still wait, as the server did not take the answer.
  final Set<int> left;

  /// How many it was for in the end.
  int done = 0;

  /// Why not, where the server said so: there may be no room for more.
  String? reason;
}
