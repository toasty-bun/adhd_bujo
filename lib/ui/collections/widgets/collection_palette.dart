import 'package:material_ui/material_ui.dart';

/// The colors a collection can be given.
const collectionPalette = <Color>[
  Color(0xFFE53935),
  Color(0xFFFB8C00),
  Color(0xFFFDD835),
  Color(0xFF43A047),
  Color(0xFF00ACC1),
  Color(0xFF1E88E5),
  Color(0xFF8E24AA),
  Color(0xFF6D4C41),
];

/// What each kind of collection is, in a line, for the sheets that pick one.
String describeCollectionKind(bool isHabit) => isHabit
    ? 'Adds a task for you on the days you choose, with a streak.'
    : 'A list you add to yourself.';

/// A row of color swatches to choose from.
class CollectionColorPicker extends StatelessWidget {
  const CollectionColorPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Color selected;
  final ValueChanged<Color> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final color in collectionPalette)
          GestureDetector(
            key: Key('paletteColor_${color.toARGB32()}'),
            onTap: () => onChanged(color),
            child: CircleAvatar(
              backgroundColor: color,
              radius: 16,
              child: color.toARGB32() == selected.toARGB32()
                  ? const Icon(Icons.check, color: Colors.white, size: 18)
                  : null,
            ),
          ),
      ],
    );
  }
}
