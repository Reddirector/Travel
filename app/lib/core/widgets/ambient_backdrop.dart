import 'package:flutter/material.dart';

/// Clean, blob-free background placeholder kept as a zero-overhead seam.
class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key, this.dark = false});

  final bool dark;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
