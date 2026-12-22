import 'package:duty_it/app/core/utils/job_distance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('distance reads as the server rounded it down', () {
    expect(JobDistance.label(0.0), '100m 이내');
    expect(JobDistance.label(0.3), '300m');
    expect(JobDistance.label(0.9), '900m');
    expect(JobDistance.label(1.0), '1.0km');
    expect(JobDistance.label(1.2), '1.2km');
    expect(JobDistance.label(9.9), '9.9km');
    expect(JobDistance.label(12.3), '12km');
    expect(JobDistance.label(100.0), '100km');
  });

  test('a screen reader hears the same distance in words', () {
    expect(JobDistance.spoken(0.0), '100미터 이내');
    expect(JobDistance.spoken(0.7), '700미터');
    expect(JobDistance.spoken(3.0), '3킬로미터');
    expect(JobDistance.spoken(3.4), '3점4킬로미터');
    expect(JobDistance.spoken(25.6), '25킬로미터');
  });
}
