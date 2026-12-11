/// What happened when the user asked to connect to a scanned Wi-Fi network.
enum WifiConnectResult {
  /// The network was saved; the phone connects when it is in range.
  saved,

  /// Android 10: the network was suggested; the user must allow it from a
  /// system notification.
  suggested,

  /// The user closed the system screen without saving.
  cancelled,

  /// The network could not be added, so Wi-Fi Settings was opened instead.
  openedSettings,

  /// Nothing worked; the user must connect by hand.
  failed,
}
