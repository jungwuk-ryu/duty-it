import 'package:duty_it/app/core/utils/job_text.dart';

/// How a job is held: `정규직`, or `계약직` for 12 months.
class JobContract {
  const JobContract(this.label, [this.notes = const []]);

  final String label;

  /// `12개월`, `정규직 전환 검토`, `시간제`, `대체인력`
  final List<String> notes;

  static JobContract? parse(String raw) {
    final text = JobText.clean(raw);
    if (text.isEmpty) return null;

    if (!text.contains('기간의 정함이')) {
      final kinds = JobText.items(text, separators: ',;/').toSet();
      return kinds.isEmpty ? null : JobContract(kinds.join('·'));
    }
    // Work24: "기간의 정함이 있는 근로계약12 개월/ 계약기간 만료 후
    // 상용직전환검토/ 파견근로 비희망/ 대체인력채용 희망"
    final months = RegExp(r'(\d+)\s*개월').firstMatch(text)?[1];
    return JobContract(text.contains('정함이 없는') ? '정규직' : '계약직', [
      if (months != null) '$months개월',
      if (text.contains('상용직전환검토')) '정규직 전환 검토',
      if (text.contains('시간(선택)제')) '시간제',
      if (RegExp(r'대체인력채용\s*희망').hasMatch(text)) '대체인력',
      if (RegExp(r'파견근로\s*희망').hasMatch(text)) '파견 근무',
    ]);
  }
}
