import 'package:flutter/material.dart';
import '../theme/akoryy_theme.dart';

class TrackSkeletonList extends StatefulWidget {
  final int itemCount;
  final bool showArtistsRow;

  const TrackSkeletonList({
    super.key,
    this.itemCount = 9,
    this.showArtistsRow = false,
  });

  @override
  State<TrackSkeletonList> createState() => _TrackSkeletonListState();
}

class _TrackSkeletonListState extends State<TrackSkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _pulse = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final baseColor = Color.lerp(
          AkoryyColors.surface,
          AkoryyColors.elevated,
          _pulse.value,
        )!;
        final highlightColor = Color.lerp(
          AkoryyColors.elevated,
          AkoryyColors.border,
          _pulse.value,
        )!;

        return ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 24),
          children: [
            if (widget.showArtistsRow) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 96,
                    height: 14,
                    decoration: BoxDecoration(
                      color: highlightColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 98,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  itemCount: 5,
                  itemBuilder: (_, _) => Container(
                    width: 78,
                    margin: const EdgeInsets.only(right: 12),
                    child: Column(
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            color: baseColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: 54,
                          height: 10,
                          decoration: BoxDecoration(
                            color: highlightColor,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            for (int i = 0; i < widget.itemCount; i++)
              _SkeletonTrackCard(
                index: i,
                coverColor: baseColor,
                barColor: highlightColor,
              ),
          ],
        );
      },
    );
  }
}

class _SkeletonTrackCard extends StatelessWidget {
  final int index;
  final Color coverColor;
  final Color barColor;

  const _SkeletonTrackCard({
    required this.index,
    required this.coverColor,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final titleWidthFactor = 0.55 + ((index % 3) * 0.14);
    final artistWidthFactor = 0.35 + ((index % 2) * 0.12);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: coverColor,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(
                  widthFactor: titleWidthFactor,
                  child: Container(
                    height: 14,
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FractionallySizedBox(
                  widthFactor: artistWidthFactor,
                  child: Container(
                    height: 11,
                    decoration: BoxDecoration(
                      color: coverColor,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 44,
            height: 24,
            decoration: BoxDecoration(
              color: coverColor,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: coverColor,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}
