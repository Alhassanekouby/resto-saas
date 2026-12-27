/// Actions qui dépendent de la plateforme (navigateur ou Android).
/// Le bon fichier est choisi à la compilation.
export 'platform_actions_io.dart' if (dart.library.js_interop) 'platform_actions_web.dart';
