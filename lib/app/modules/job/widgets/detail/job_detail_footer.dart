import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

class JobDetailFooter extends StatelessWidget {
  final JobSourceType sourceType;

  const JobDetailFooter({super.key, required this.sourceType});

  @override
  Widget build(BuildContext context) {
    final isWork24 = sourceType == JobSourceType.work24;
    final sourceName = sourceType.displayName.isEmpty
        ? '정보 출처 미제공'
        : sourceType.displayName;
    final credit = _credit;
    final textStyle = TextStyle(
      color: context.colors.text,
      fontSize: 10,
      fontWeight: FontWeight.w400,
      height: 1.40,
    );

    return Container(
      width: double.infinity,
      color: context.colors.subtleSurface,
      padding: const EdgeInsets.fromLTRB(28, 11, 28, 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '정보출처',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 9,
                  fontWeight: FontWeight.w400,
                  height: 1.60,
                ),
              ),
              const SizedBox(height: 7),
              if (isWork24)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Image.asset(
                    Assets.icons.work24.path,
                    width: 79,
                    height: 22,
                    fit: BoxFit.contain,
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.colors.border),
                  ),
                  child: Text(
                    sourceName,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.40,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 15),
              child: credit.domain == null
                  ? Text(credit.lead, style: textStyle)
                  : Text.rich(
                      TextSpan(
                        style: textStyle,
                        children: [
                          TextSpan(text: credit.lead),
                          TextSpan(
                            text: '(${credit.domain})\n',
                            style: TextStyle(color: context.colors.link),
                          ),
                          TextSpan(text: credit.tail),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// What the footer says about each source. When [domain] is set it is shown
  /// in link colour between [lead] and [tail].
  ///
  /// Work24 requires its no-copy notice. JOB-ALIO data comes from data.go.kr
  /// dataset 15125273, which has no usage restriction, so it is only credited.
  /// No ministry is named for JOB-ALIO because that would need an app release
  /// to correct after a government reorganisation.
  ({String lead, String? domain, String tail}) get _credit =>
      switch (sourceType) {
        JobSourceType.work24 => (
          lead: '본 자료는 고용노동부 고용24',
          domain: 'www.work24.go.kr',
          tail: '에서 제공된 정보이며, 무단복제 및 배포를 금지합니다.',
        ),
        JobSourceType.alio => (
          lead: '본 자료는 공공기관 채용정보 잡알리오',
          domain: 'job.alio.go.kr',
          tail: '에서 제공된 정보입니다.',
        ),
        JobSourceType.saramin => (
          lead: '사람인에서 제공된 채용 정보입니다.',
          domain: null,
          tail: '',
        ),
        JobSourceType.hospital => (
          lead: '병원 채용 페이지에 올라온 공고예요. 지원하기 전에 원문을 확인해 주세요.',
          domain: null,
          tail: '',
        ),
        // A missing source must not read as a provider name.
        JobSourceType.unknown => (
          lead: '지원 방법과 최신 모집 조건은 채용기관의 안내를 확인해 주세요.',
          domain: null,
          tail: '',
        ),
      };
}
