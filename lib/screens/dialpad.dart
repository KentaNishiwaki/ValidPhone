import 'package:flutter/material.dart';

class Dialpad extends StatelessWidget {
  const Dialpad({super.key, required this.onDigit, this.maxWidth = 360});

  final ValueChanged<String> onDigit;

  /// The keypad is 4 rows of keys, each 1/4.5 of this width tall.
  final double maxWidth;

  static const _keys = [
    ['1', ''], ['2', 'ABC'], ['3', 'DEF'],
    ['4', 'GHI'], ['5', 'JKL'], ['6', 'MNO'],
    ['7', 'PQRS'], ['8', 'TUV'], ['9', 'WXYZ'],
    ['*', ''], ['0', '+'], ['#', ''],
  ];

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.5,
        children: [
          for (final k in _keys)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onDigit(k[0]),
              onLongPress: k[0] == '0' ? () => onDigit('+') : null,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(k[0], style: Theme.of(context).textTheme.headlineMedium),
                  if (k[1].isNotEmpty) Text(k[1], style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
