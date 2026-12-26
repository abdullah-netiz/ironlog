/// A problem whose [message] is written for the person using the app.
abstract interface class Explained implements Exception {
  String get message;
}
