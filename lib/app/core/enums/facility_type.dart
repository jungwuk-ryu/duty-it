import 'package:json_annotation/json_annotation.dart';

/// What kind of employer a posting is from.
///
/// The server does not say, so it is read from the company's name, the
/// posting's title and the industry. The iOS and Android widgets follow the
/// same rules; `test/fixtures/home_widgets.json` holds all three to them.
enum FacilityType {
  @JsonValue('HOSPITAL')
  hospital('병원·의원', 'HOSPITAL'),
  @JsonValue('CARE_HOSPITAL')
  careHospital('요양병원', 'CARE_HOSPITAL'),
  @JsonValue('CARE_FACILITY')
  careFacility('요양원·복지시설', 'CARE_FACILITY'),
  @JsonValue('OTHER')
  other('그 외', 'OTHER');

  const FacilityType(this.displayName, this.code);

  final String displayName;

  /// The name links and the widgets' settings use.
  final String code;

  static FacilityType? fromCode(String code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    return null;
  }

  /// No hospitals, though their postings may have the word.
  static final _notHospital = RegExp('이송단|구급차|응급환자이송|동물 ?병원');
  static final _elderlyHospital = RegExp('요양 ?병원|노인병원|노인전문병원');
  static final _hospital = RegExp('병원|의원|의료원|의학원|암센터|혈액원|보건소');

  /// Neither, though the industry they give may be health or care.
  static final _neither = RegExp('교육원|간호학원|산후조리원');
  static final _medicalIndustry = RegExp('병원|의원|의료업|보건업');
  static final _careFacility = RegExp(
    '요양원|요양센터|복지|재가|주간보호|주야간|데이케어|방문|실버|양로|케어|노인',
  );
  static final _careIndustry = RegExp('노인|복지|요양');

  static FacilityType of({
    required String company,
    required String title,
    required String industry,
  }) {
    final text = '$company $title';
    if (_notHospital.hasMatch(text)) return other;
    if (_elderlyHospital.hasMatch(text) || industry.contains('요양 병원')) {
      return careHospital;
    }
    if (_hospital.hasMatch(text)) return hospital;
    if (_neither.hasMatch(text)) return other;
    final looksLikeCare = _careFacility.hasMatch(text);
    if (_medicalIndustry.hasMatch(industry) && !looksLikeCare) return hospital;
    if (looksLikeCare || _careIndustry.hasMatch(industry)) return careFacility;
    return other;
  }
}
