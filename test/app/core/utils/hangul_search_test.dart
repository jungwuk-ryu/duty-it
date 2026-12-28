import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds a name by a part of it or by its first consonants', () {
    expect(HangulSearch.finds('지수', '박지수'), isTrue);
    expect(HangulSearch.finds('ㅈㅅ', '박지수'), isTrue);
    expect(HangulSearch.finds('ㅂㅈㅅ', '박지수'), isTrue);
    expect(HangulSearch.finds('ㅅㅈ', '박지수'), isFalse);
    expect(HangulSearch.finds('김', '박지수'), isFalse);
  });

  test('looks past spaces and capitals', () {
    expect(HangulSearch.finds(' 입사동기 ', '입사 동기'), isTrue);
    expect(HangulSearch.finds('kim', 'Kim Jisu'), isTrue);
    expect(HangulSearch.finds('  ', '누구나'), isTrue);
  });

  test('files names as a phone book does', () {
    expect(HangulSearch.headingOf('김서연'), 'ㄱ');
    expect(HangulSearch.headingOf('꽃님'), 'ㄱ');
    expect(HangulSearch.headingOf('amy'), 'A');
    expect(HangulSearch.headingOf('7층'), '#');
    expect(HangulSearch.headingOf(''), '#');
  });
}
