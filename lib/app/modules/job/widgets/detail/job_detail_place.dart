import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_distance.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/core/utils/job_station.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/widgets/fact_chip.dart';
import 'package:flutter/material.dart';

/// Where one works, and how to get there.
class JobDetailPlace extends StatelessWidget {
  const JobDetailPlace({
    super.key,
    required this.address,
    required this.station,
    required this.distanceKm,
    required this.onOpenMap,
    required this.onCopy,
  });

  final String address;
  final JobStation? station;

  /// How far it is from the user, where the list it opened from knows.
  final double? distanceKm;
  final VoidCallback onOpenMap;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final region = JobListSummary.location(address);
    final distance = distanceKm;
    final station = this.station;
    return JobDetailSection(
      part: JobDetailPart.place,
      headline: distance != null
          ? '내 위치에서 ${JobDistance.label(distance)} 거리예요'
          : station?.distance != null
          ? '${station!.name}에서 ${station.distance} 거리예요'
          : '$region에 있어요',
      spoken: distance == null
          ? null
          : '내 위치에서 ${JobDistance.spoken(distance)} 거리예요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (address != region)
            SelectableText(
              address,
              style: TextStyle(color: colors.text, fontSize: 15, height: 1.6),
            ),
          if (station != null) _Station(station),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  child: _Action(
                    icon: Icons.map_outlined,
                    label: '지도에서 보기',
                    onPressed: onOpenMap,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Action(
                    icon: Icons.copy_rounded,
                    label: '주소 복사',
                    onPressed: onCopy,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The regions of a posting that is open in several and gives no address.
class JobDetailPlaces extends StatelessWidget {
  const JobDetailPlaces({super.key, required this.places});

  final List<String> places;

  @override
  Widget build(BuildContext context) => JobDetailSection(
    part: JobDetailPart.place,
    headline: '근무 지역이 여러 곳이에요',
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [for (final place in places) FactChip(text: place)],
    ),
  );
}

class _Station extends StatelessWidget {
  const _Station(this.station);

  final JobStation station;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final JobStation(:line, :name, :exit, :distance) = station;
    final place = [name, ?exit].join(' ');
    return MergeSemantics(
      child: Row(
        children: [
          Icon(
            Icons.subway_rounded,
            size: 18,
            color: colors.icon,
            applyTextScaling: true,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '$line $place${distance == null ? '' : '에서 $distance'}',
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 14.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.text,
        side: BorderSide(color: colors.border),
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: Icon(icon, size: 18, color: colors.icon),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}
