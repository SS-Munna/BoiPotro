import 'package:firebase_core/firebase_core.dart';

// Firebase client settings for the Boi Potro project.
abstract final class HostedFirebaseOptions {
  static const web = FirebaseOptions(
    apiKey: 'AIzaSyBZVFMLSf85ZdqXFNemmT06goP76tfeU-k',
    appId: '1:361402250667:web:a65734402ae40fd66d0eee',
    messagingSenderId: '361402250667',
    projectId: 'boi-potro',
    authDomain: 'boi-potro.firebaseapp.com',
  );

  static const ios = FirebaseOptions(
    apiKey: 'AIzaSyAaTK0BR_8lgCMP20C5hv5m2iHPaBoGLbE',
    appId: '1:361402250667:ios:37564b0b6703d0746d0eee',
    messagingSenderId: '361402250667',
    projectId: 'boi-potro',
    iosBundleId: 'com.solaimanmunna.boipotro',
  );
}
