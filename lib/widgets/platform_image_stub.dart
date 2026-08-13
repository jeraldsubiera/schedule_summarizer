import 'package:flutter/material.dart';

Widget buildPlatformImage(String imageUrl) {
  return Image.network(
    imageUrl,
    fit: BoxFit.contain,
    loadingBuilder: (context, child, loadingProgress) {
      if (loadingProgress == null) return child;
      return const Center(child: CircularProgressIndicator());
    },
    errorBuilder: (context, error, stackTrace) {
      return const Center(child: Icon(Icons.error));
    },
  );
}
