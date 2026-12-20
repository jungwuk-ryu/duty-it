import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  final urls = <String>[];

  @override
  Future<Response<T>> get<T>(
    String url, {
    Map<String, String>? headers,
    String? contentType,
    Map<String, dynamic>? query,
    Decoder<T>? decoder,
  }) async {
    urls.add(url);
    return Response<T>(
      statusCode: 200,
      bodyString:
          '{"content":[{"id":3,"wantedTitle":"응급실 간호사",'
          '"distanceKm":0.0}],'
          '"pageInfo":{"hasNext":false,"nextCursor":null,"pageSize":10}}',
    );
  }
}

void main() {
  test('nearby postings send the place, the radius and the order', () async {
    final api = _Api();
    final origin = NearbyOrigin(
      latitude: 37.56654,
      longitude: 126.97797,
      approximate: false,
      foundAt: DateTime(2026, 12, 20),
    );

    final result = await api.getJobPostings(
      bookmarked: false,
      field: 'DISTANCE',
      workRegions: const [],
      employmentTypes: const [],
      origin: origin,
      radiusKm: 5,
    );

    final query = Uri.parse(api.urls.single).queryParameters;
    expect(query['field'], 'DISTANCE');
    expect(query['latitude'], '37.567');
    expect(query['longitude'], '126.978');
    expect(query['radiusKm'], '5');
    final job =
        (result as RequestSuccess<JobPostingsResponse>).data.jobs.single;
    expect(job.distanceKm, 0.0);
  });

  test('without a place nothing about location is sent', () async {
    final api = _Api();

    await api.getJobPostings(
      bookmarked: false,
      workRegions: const [],
      employmentTypes: const [],
    );

    final query = Uri.parse(api.urls.single).queryParameters;
    expect(query.keys, isNot(contains('latitude')));
    expect(query.keys, isNot(contains('longitude')));
    expect(query.keys, isNot(contains('radiusKm')));
  });

  test('a posting keeps its distance out of what is stored', () {
    final job = JobPosting.fromJson({'id': 1, 'distanceKm': 2.4});

    expect(job.distanceKm, 2.4);
    expect(job.toJson().keys, isNot(contains('distanceKm')));
  });
}
