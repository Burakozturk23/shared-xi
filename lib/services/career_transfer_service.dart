import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/rewarded_ad_models.dart';
import 'auth_service.dart';
import 'energy_service.dart';

class CareerTransferService {
  CareerTransferService({
    EnergyService? transport,
    this.mysteryChain = false,
    this.fakeClub = false,
    String? Function()? currentUser,
    Future<String> Function()? ensureUid,
    bool Function()? isGoogleAccount,
  })  : transport = transport ?? EnergyService(),
        currentUser = currentUser ?? (() => AuthService.uid),
        _ensureUid = ensureUid,
        _isGoogleAccount = isGoogleAccount;
  final EnergyService transport;
  final String? Function() currentUser;
  final Future<String> Function()? _ensureUid;
  final bool Function()? _isGoogleAccount;
  final bool mysteryChain;
  final bool fakeClub;
  String? owner;
  Future<String> _resolveUid() async {
    if (_ensureUid != null) return _ensureUid();
    return (await AuthService.ensureGuestSignedIn()).uid;
  }
  bool get _hasGoogleAccount =>
      _isGoogleAccount != null ? _isGoogleAccount() : AuthService.isGoogleAccount;
  void _checkOwner(String? uid) {
    if (uid == null || currentUser() != uid || owner != null && owner != uid) {
      throw StateError('Hesap değişti. Ekranı yeniden aç.');
    }
    owner = uid;
  }
  Future<Map<String, dynamic>> _replay(SharedPreferences prefs, String key, String uid) async {
    final pending = rewardMap(jsonDecode(prefs.getString(key)!));
    _checkOwner(uid);
    try {
      final result = await transport.call('${pending['call']}', rewardMap(pending['input']));
      _checkOwner(uid);
      if (result['room'] is Map) {
        final room = rewardMap(result['room']);
        await prefs.setString('career_transfer.room.$uid.${room['mode']}', '${room['id']}');
      }
      _checkOwner(uid);
      await prefs.remove(key);
      _checkOwner(uid);
      return result;
    } on FirebaseFunctionsException catch (e) {
      _checkOwner(uid);
      if (!['unavailable', 'deadline-exceeded', 'internal', 'unknown', 'cancelled'].contains(e.code)) {
        await prefs.remove(key);
      }
      rethrow;
    }
  }
  Future<Map<String, dynamic>> load(String mode) async {
    final user = await AuthService.ensureGuestSignedIn();
    _checkOwner(user.uid);
    final prefs = await SharedPreferences.getInstance();
    final key = 'career_transfer.pending.${user.uid}.$mode';
    if (prefs.containsKey(key)) await _replay(prefs, key, user.uid);
    final result = await transport.call(fakeClub ? 'getFakeClub' : mysteryChain ? 'getMysteryChain' : 'getCareerTransfer', {'mode': mode});
    result['energy'] = await transport.status();
    _checkOwner(user.uid);
    return result;
  }
  Future<Map<String, dynamic>> mutate(String call, Map<String, dynamic> input) async {
    final user = await AuthService.ensureGuestSignedIn();
    _checkOwner(user.uid);
    final prefs = await SharedPreferences.getInstance();
    final key = 'career_transfer.pending.${user.uid}.${input['mode']}';
    if (prefs.containsKey(key)) throw StateError('Önce Yenile ile bekleyen işlemi tamamla.');
    if (!await prefs.setString(key, jsonEncode({'call': call,
      'input': {...input, 'requestId': EnergyService.requestId()}}))) {
      throw StateError('İşlem kaydedilemedi; tekrar dene.');
    }
    return _replay(prefs, key, user.uid);
  }
  Future<Map<String, dynamic>> onlineLoad(String mode) async {
    final uid = await _resolveUid();
    _checkOwner(uid);
    final prefs = await SharedPreferences.getInstance();
    final key = 'career_transfer.pending.$uid.$mode';
    if (prefs.containsKey(key)) await _replay(prefs, key, uid);
    final status = await transport.call(mode == 'fake_club_duel' ? 'getFakeClub' : mode == 'mystery_duel' ? 'getMysteryChain' : 'getCareerTransfer',
      {'mode': mode == 'fake_club_duel' ? 'fake_endless' : mode == 'mystery_duel' ? 'mystery' : mode == 'career_race' ? 'career' : 'transfer'});
    final roomKey = 'career_transfer.room.$uid.$mode';
    final roomId = prefs.getString(roomKey);
    if (roomId != null) {
      try {
        final r = await transport.call('actCareerTransferOnline', {'mode': mode, 'version': status['version'],
          'roomId': roomId, 'action': 'poll'});
        status['room'] = r['room'];
      } on FirebaseFunctionsException catch (e) {
        if (!['not-found', 'permission-denied'].contains(e.code)) rethrow;
        _checkOwner(uid);
        await prefs.remove(roomKey);
      }
    } else if (_hasGoogleAccount) {
      try {
        final resumed = await transport.call('enterCareerTransferOnline', {
          'mode': mode,
          'version': status['version'],
          'action': 'resume',
          'requestId': EnergyService.requestId(),
        });
        _checkOwner(uid);
        if (resumed['room'] is Map) {
          final room = rewardMap(resumed['room']);
          final resumedId = '${room['id'] ?? ''}';
          if (resumedId.isNotEmpty) {
            status['room'] = room;
            await prefs.setString(roomKey, resumedId);
          }
        }
      } on FirebaseFunctionsException catch (e) {
        if (!['not-found', 'permission-denied', 'failed-precondition'].contains(e.code)) rethrow;
      }
    }
    _checkOwner(uid);
    return status;
  }
  Future<Map<String, dynamic>> _read(String call, Map<String, dynamic> input) async {
    final uid = currentUser(); _checkOwner(uid);
    final result = await transport.call(call, input);
    _checkOwner(uid); return result;
  }
  Future<Map<String, dynamic>> poll(Map<String, dynamic> input) => _read('actCareerTransferOnline', input);
  Future<Map<String, dynamic>> sendEmote(Map<String, dynamic> room, String emoteId) =>
      _read('actCareerTransferOnline', {
        'mode': room['mode'],
        'version': room['version'],
        'roomId': room['id'],
        'action': 'emote',
        'emoteId': emoteId,
      });
  Future<Map<String, dynamic>> search(Map<String, dynamic> input) => _read(mysteryChain ? 'searchMysteryChain' : 'searchCareerTransfer', input);
  Future<void> watchHint(String mode, String sessionId, {String? boostId, String? itemId}) async {
    final status = await transport.call('getRewardedAdStatus');
    await transport.watch('${mode == 'fake_endless' ? 'fake_club' : mode == 'mastermind' ? 'chain' : mode}_hint', pro: boostId == null && itemId == null && status['pro'] == true, context: {'sessionId': sessionId, if (boostId != null) 'boostId': boostId, if (itemId != null) 'itemId': itemId});
  }
}
