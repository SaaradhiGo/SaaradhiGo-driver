import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/on_screen_offer_accept.dart';

void main() {
  test('Accept before the card is built is held, then accepts once built', () {
    // Round 9, Moto G: the app resumed from the notification before the card
    // that the socket presented in the background had ever been built.
    final gate = OnScreenOfferAccept();
    var accepted = 0;
    gate.cardShown(42);
    expect(gate.request(42), isTrue);
    expect(accepted, 0);
    gate.cardBuilt(42, () => accepted++);
    expect(accepted, 1);
  });

  test('Accept with the card already built accepts at once', () {
    final gate = OnScreenOfferAccept();
    var accepted = 0;
    gate.cardShown(42);
    gate.cardBuilt(42, () => accepted++);
    expect(gate.request(42), isTrue);
    expect(accepted, 1);
  });

  test('an Accept for another trip is not this card\'s', () {
    final gate = OnScreenOfferAccept();
    var accepted = 0;
    gate.cardShown(42);
    gate.cardBuilt(42, () => accepted++);
    expect(gate.request(7), isFalse);
    expect(accepted, 0);
  });

  test('a closed card is never accepted by a late press or rebuild', () {
    final gate = OnScreenOfferAccept();
    var accepted = 0;
    gate.cardShown(42);
    gate.request(42);
    gate.cardClosed();
    gate.cardBuilt(42, () => accepted++);
    expect(gate.request(42), isFalse);
    expect(accepted, 0);
  });

  test('a rebuild of the card does not accept twice', () {
    final gate = OnScreenOfferAccept();
    var accepted = 0;
    gate.cardShown(42);
    gate.request(42);
    gate.cardBuilt(42, () => accepted++);
    gate.cardBuilt(42, () => accepted++);
    expect(accepted, 1);
  });
}
