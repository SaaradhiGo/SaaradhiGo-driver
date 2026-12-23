import 'package:flutter/foundation.dart';

/// Accept pressed on the notification of the offer card that is up.
///
/// Round 9, Moto G: with the app in the background the socket presents the
/// offer while no frames are drawn, so the card's builder has not run when
/// the driver presses Accept on the notification and the app resumes. The
/// card's accept steps did not exist yet and the press was lost; the card
/// then counted down to expiry. This holds such a press until the card is
/// built, then accepts through the card's own steps.
class OnScreenOfferAccept {
  int? _onScreen;
  VoidCallback? _accept;
  int? _waiting;

  /// The card for [tripId] has been asked for (it may not be built yet).
  void cardShown(int tripId) {
    _onScreen = tripId;
    _accept = null;
    _waiting = null;
  }

  /// The card for [tripId] is built; [accept] runs its Accept steps.
  void cardBuilt(int tripId, VoidCallback accept) {
    if (_onScreen != tripId) return;
    _accept = accept;
    if (_waiting == tripId) {
      _waiting = null;
      accept();
    }
  }

  /// The card is gone (answered, expired or dismissed).
  void cardClosed() {
    _onScreen = null;
    _accept = null;
    _waiting = null;
  }

  /// Accept for [tripId] from the notification. True when it concerns the
  /// card that is up (accepted now, or as soon as it is built).
  bool request(int tripId) {
    if (_onScreen != tripId) return false;
    final accept = _accept;
    if (accept != null) {
      accept();
    } else {
      _waiting = tripId;
    }
    return true;
  }
}
