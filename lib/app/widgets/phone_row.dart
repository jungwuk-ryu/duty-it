import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/phone_call.dart';
import 'package:flutter/material.dart';

/// A number to call on a detail page, and whose it is.
class PhoneRow extends StatelessWidget {
  const PhoneRow({
    super.key,
    required this.label,
    required this.phone,
    required this.onCall,
  });

  final String label;
  final String phone;

  /// Null where a bigger button does it.
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isPartial = PhoneCall.lacksAreaCode(phone);
    return Row(
      children: [
        Icon(Icons.call_outlined, size: 21, color: colors.muted),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isPartial ? '$label · 지역번호 미등록' : label,
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
              const SizedBox(height: 4),
              SelectableText(
                phone,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (!isPartial && onCall != null)
          OutlinedButton(
            onPressed: onCall,
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.text,
              side: BorderSide(color: colors.border),
              minimumSize: const Size(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('전화하기'),
          ),
      ],
    );
  }
}
