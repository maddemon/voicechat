import 'package:flutter/material.dart';

class SliderConfigCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double) labelBuilder;
  final String Function(double) displayValueBuilder;
  final ValueChanged<double> onChanged;

  const SliderConfigCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.labelBuilder,
    required this.displayValueBuilder,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text(title, style: theme.textTheme.titleMedium),
                const Spacer(),
                Text(
                  displayValueBuilder(value),
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              description,
              style: TextStyle(
                color: theme.colorScheme.outline,
                fontSize: 13.0,
              ),
            ),
            const SizedBox(height: 12.0),
            Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              label: labelBuilder(value),
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
