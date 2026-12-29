import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('endings follow the last sound of the word', () {
    expect(KoreanParticle.object('행사'), '를');
    expect(KoreanParticle.object('일정'), '을');
    expect(KoreanParticle.subject('교육'), '이');
    expect(KoreanParticle.subject('오프'), '가');
    expect(KoreanParticle.topic('표시'), '는');
    expect(KoreanParticle.topic('제목'), '은');
    expect(KoreanParticle.isA('3교대'), '예요');
    expect(KoreanParticle.isA('나이트 전담'), '이에요');
    expect(KoreanParticle.wasA('나이트'), '였어요');
    expect(KoreanParticle.wasA('쉬는 날'), '이었어요');
    expect(KoreanParticle.and('고양이'), '와');
    expect(KoreanParticle.and('곰'), '과');
    expect(KoreanParticle.by('3교대'), '로');
    expect(KoreanParticle.by('이브닝'), '으로');
    // ㄹ is the one final consonant that takes 로.
    expect(KoreanParticle.by('지하철'), '로');
  });
}
