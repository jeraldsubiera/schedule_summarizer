import 'package:web/web.dart' as web;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

Widget buildPlatformImage(String imageUrl) {
  final viewId = 'img_${imageUrl.hashCode}';
  
  // Register the view factory for this image
  ui_web.platformViewRegistry.registerViewFactory(viewId, (int id) {
    final img = web.HTMLImageElement()
      ..src = imageUrl
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'contain';
    return img;
  });
  
  return HtmlElementView(
    key: ValueKey(imageUrl),
    viewType: viewId,
  );
}
