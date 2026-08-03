import 'dart:html' as html;

void launchWhatsApp(String text) {
  final url = "https://wa.me/?text=${Uri.encodeComponent(text)}";
  html.window.location.href = url;
}
