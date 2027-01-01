/// Fonctions qui dépendent de la plateforme : navigateur (site du menu) ou
/// téléphone (appli Android / iPhone). Le bon fichier est choisi à la compilation.
export 'device_io.dart' if (dart.library.js_interop) 'device_web.dart';
