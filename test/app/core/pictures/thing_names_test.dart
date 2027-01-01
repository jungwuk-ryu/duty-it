import 'package:duty_it/app/core/pictures/thing_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names a thing by the word that says most', () {
    // What an iPhone says of pictures, the likeliest first.
    expect(ThingNames.of(['animal', 'bird', 'raptor', 'owl']), '올빼미');
    expect(ThingNames.of(['dessert', 'food', 'gingerbread']), '진저브레드');
    expect(ThingNames.of(['flower', 'plant', 'sunflower']), '해바라기');
    expect(ThingNames.of(['cactus', 'plant']), '선인장');
    expect(
      ThingNames.of(['tableware', 'utensil', 'drink', 'liquid', 'coffee']),
      '커피',
    );
    expect(ThingNames.of(['animal', 'mammal', 'canine', 'dog', 'pug']), '강아지');
  });

  test('takes a general word where there is no other', () {
    expect(ThingNames.of(['animal', 'bird']), '새');
    expect(ThingNames.of(['ball', 'recreation', 'sport']), '공');
  });

  test('has no name for what nobody would call a thing', () {
    expect(ThingNames.of([]), isNull);
    expect(ThingNames.of(['structure', 'nest']), isNull);
    expect(ThingNames.of(['people', 'adult', 'crowd']), isNull);
  });
}
