import 'dart:js' as js;
import 'dart:ui_web' as ui_web;
import 'dart:html' as html;

void Function(String name, String email, String picture)? _onSignInCallback;

void registerGoogleSignInView(void Function(String name, String email, String picture) onSignIn) {
  _onSignInCallback = onSignIn;
  ui_web.platformViewRegistry.registerViewFactory(
    'google-signin-button',
    (int viewId) {
      final container = html.DivElement()
        ..id = 'google-signin-btn'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'flex'
        ..style.justifyContent = 'center'
        ..style.alignItems = 'center';
      
      html.window.requestAnimationFrame((_) {
        try {
          js.context['googleSignInHelper'].callMethod('renderButton', ['google-signin-btn']);
        } catch (e) {
          print("Error rendering Google Sign-In button: $e");
        }
      });
      
      return container;
    },
  );
}

void initializeGoogleSignIn(String clientId, void Function(String name, String email, String picture) onSignIn) {
  _onSignInCallback = onSignIn;
  try {
    js.context['googleSignInHelper'].callMethod('initialize', [
      clientId,
      js.allowInterop((js.JsObject user) {
        final email = user['email'] as String;
        final name = user['name'] as String;
        final picture = user['picture'] as String;
        _onSignInCallback?.call(name, email, picture);
      })
    ]);
  } catch (e) {
    print("Error initializing Google Sign-In: $e");
  }
}

String getPlatformOrigin() => html.window.location.origin;
