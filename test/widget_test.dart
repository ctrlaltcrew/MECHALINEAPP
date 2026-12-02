import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechaline/models/fare.dart';
import 'package:mechaline/screens/client/client_active_request_screen.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent, AuthState, SignOutReason;

void main() {
  test('only a sign-out by the server counts as a session that ended', () {
    AuthState out(SignOutReason r) =>
        AuthState(AuthChangeEvent.signedOut, null, signOutReason: r);
    expect(sessionEnded(out(SignOutReason.sessionExpired)), isTrue);
    expect(sessionEnded(out(SignOutReason.userInitiated)), isFalse);
    expect(sessionEnded(const AuthState(AuthChangeEvent.initialSession, null)), isFalse);
  });

  test('money is whole rupees with separators', () {
    expect(rs(99999999), 'Rs 99,999,999');
    expect(rs(1500.75), 'Rs 1,501');
    expect(rs(null), 'Rs 0');
  });

  test('prices from 1 to 1,000,000 are accepted', () {
    expect(parseAmount(' 2500 '), 2500);
    expect(parseAmount('1000000'), 1000000);
    for (final bad in ['', '0', '-5', '12.5', 'abc', '1000001']) {
      expect(parseAmount(bad), isNull, reason: bad);
    }
  });

  test('coordinates are checked', () {
    expect(parseCoordinate('31.48', 90), 31.48);
    for (final bad in ['', 'abc', '200', 'NaN']) {
      expect(parseCoordinate(bad, 90), isNull, reason: bad);
    }
  });

  test('phone numbers', () {
    expect(isValidPhone('0300 123-4567'), isTrue);
    expect(isValidPhone('+923001234567'), isTrue);
    for (final bad in ['', 'asdf', '12345', '0300abc4567']) {
      expect(isValidPhone(bad), isFalse, reason: bad);
    }
  });

  test('errors never show technical text', () {
    expect(friendlyError(const SocketException('Failed host lookup: x.supabase.co')),
        contains('No internet'));
    expect(friendlyError(StateError('secret detail')), isNot(contains('secret')));
    expect(friendlyError(const LocationOff('Location is off')), 'Location is off');
  });

  test('addresses have no plus codes or repeats', () {
    expect(
        LocationService.joinAddress(['G9C5+5F5', 'G9C5+5F5, Lahore', 'Gulberg III', 'Lahore']),
        'Lahore, Gulberg III');
  });

  test('day labels use calendar days', () {
    final now = DateTime.now();
    expect(dayLabel(DateTime(now.year, now.month, now.day)), 'Today');
    expect(dayLabel(DateTime(now.year, now.month, now.day - 1, 23, 59)), 'Yesterday');
  });

  test('a finished job shows as finished, whatever the fare', () {
    final fare = Fare.fromMap({
      'service_request_id': 'r',
      'amount': 100,
      'client_confirmed': true,
      'mechanic_confirmed': true,
    }, 'f');
    expect(requestProgress('completed', fare).$1, 4);
    expect(requestProgress('accepted', fare).$1, 3);
    expect(requestProgress('accepted', null).$1, 1);
    expect(requestProgress('pending', null).$1, 0);
  });

  testWidgets('a live query is opened again after its first load fails', (tester) async {
    var opened = 0;
    final got = <int>[];
    final errors = <Object>[];
    final sub = live<int>(() => ++opened == 1
        ? Stream<int>.error(const SocketException('offline'))
        : Stream.value(7)).listen(got.add, onError: errors.add);
    await tester.pump(const Duration(seconds: 1));
    expect(errors, hasLength(1));
    await tester.pump(const Duration(seconds: 5));
    expect(got, [7]);
    unawaited(sub.cancel()); // fake time: awaiting would never finish
  });

  test('a kept live query can be listened to again', () async {
    final kept = live(() => Stream.value(1).asyncMap((v) async => v));
    expect(await kept.first, 1);
    expect(await kept.first, 1);
  });

  testWidgets('an unrated mechanic has no made-up score', (tester) async {
    expect(ratingLabel(0), 'New');
    expect(ratingLabel(4.66), '4.7');
    await tester.pumpWidget(const MaterialApp(home: Avatar(name: 'husnain')));
    expect(find.text('H'), findsOneWidget);
  });
}
