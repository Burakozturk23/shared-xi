import 'package:flutter/material.dart';

import '../models/grid_sub_type.dart';

/// Online’da seçilebilir oyun modları.
enum OnlinePlayMode {
  sharedXi,
  clubCountry,
  gridClassic,
  gridRandom,
  gridReverse,
  randomFive,
  cinko,
  loto,
  clubManager,
  letterDuel,
  playerAuction,
  careerRace,
  transferDuel,
  mysteryDuel,
  fakeClubDuel,
}

const onlineModeGroups = ['Bağlantı & Grid', 'Hız & Kadro', 'Oyuncu Düelloları'];

extension OnlinePlayModeX on OnlinePlayMode {
  String get group => switch (this) {
    OnlinePlayMode.sharedXi || OnlinePlayMode.clubCountry || OnlinePlayMode.gridClassic ||
    OnlinePlayMode.gridRandom || OnlinePlayMode.gridReverse => onlineModeGroups[0],
    OnlinePlayMode.randomFive || OnlinePlayMode.cinko || OnlinePlayMode.loto ||
    OnlinePlayMode.clubManager => onlineModeGroups[1],
    _ => onlineModeGroups[2],
  };

  String get title {
    switch (this) {
      case OnlinePlayMode.fakeClubDuel: return 'Sahte Kulüp Düellosu';
      case OnlinePlayMode.mysteryDuel: return 'Gizem Düellosu';
      case OnlinePlayMode.careerRace: return 'Kariyer Yarışı';
      case OnlinePlayMode.transferDuel: return 'Transfer Düellosu';
      case OnlinePlayMode.sharedXi:
        return 'Kulüp × Kulüp';
      case OnlinePlayMode.clubCountry:
        return 'Kulüp × Ülke';
      case OnlinePlayMode.gridClassic:
        return 'Grid · Klasik';
      case OnlinePlayMode.gridRandom:
        return 'Grid · Rastgele';
      case OnlinePlayMode.gridReverse:
        return 'Grid · Ters';
      case OnlinePlayMode.randomFive:
        return 'Rastgele Beş';
      case OnlinePlayMode.cinko:
        return 'Çinko';
      case OnlinePlayMode.loto:
        return 'Football Loto';
      case OnlinePlayMode.clubManager:
        return 'Club Manager';
      case OnlinePlayMode.letterDuel:
        return 'Harf Düellosu';
      case OnlinePlayMode.playerAuction:
        return 'Açık Artırma';
    }
  }

  String get subtitle {
    switch (this) {
      case OnlinePlayMode.fakeClubDuel: return '10 soru · sahte kulübü bul';
      case OnlinePlayMode.mysteryDuel: return '5 futbolcu · eş zamanlı ipuçları';
      case OnlinePlayMode.careerRace: return '6 tur · eksik kulüp, kronoloji ve gizemli kariyer';
      case OnlinePlayMode.transferDuel: return '6 transfer · 45 sn/tur · 4 kademeli ipucu';
      case OnlinePlayMode.sharedXi:
        return 'İki takımın ortak oyuncularını bul';
      case OnlinePlayMode.clubCountry:
        return 'Kulüp + milliyet kesişimindeki oyuncuları bul';
      case OnlinePlayMode.gridClassic:
        return '3×3 kriter · üçlü';
      case OnlinePlayMode.gridRandom:
        return 'Sırayla ikili çek · tahtayı kur';
      case OnlinePlayMode.gridReverse:
        return 'Oyuncular hazır · ortak nokta';
      case OnlinePlayMode.randomFive:
        return '5 tur · her turda yeni beşli, tek tahmin';
      case OnlinePlayMode.cinko:
        return '5×5 · satır/sütun çinko';
      case OnlinePlayMode.loto:
        return '4×4 kriter · 16 oyuncu · 3 dk maç';
      case OnlinePlayMode.clubManager:
        return 'Draft · 11 kur · canlı maç simülasyonu';
      case OnlinePlayMode.letterDuel:
        return 'Gizli harfini seç, kesişen baş harflerle ilk futbolcuyu sen bul';
      case OnlinePlayMode.playerAuction:
        return '20 bütçeyle 14 futbolcudan en değerli 5’liyi kur';
    }
  }

  IconData get icon {
    switch (this) {
      case OnlinePlayMode.fakeClubDuel: return Icons.policy_outlined;
      case OnlinePlayMode.mysteryDuel: return Icons.person_search_outlined;
      case OnlinePlayMode.careerRace: return Icons.route;
      case OnlinePlayMode.transferDuel: return Icons.travel_explore;
      case OnlinePlayMode.sharedXi:
        return Icons.shield_outlined;
      case OnlinePlayMode.clubCountry:
        return Icons.public;
      case OnlinePlayMode.gridClassic:
        return Icons.grid_3x3;
      case OnlinePlayMode.gridRandom:
        return Icons.shuffle;
      case OnlinePlayMode.gridReverse:
        return Icons.swap_vert;
      case OnlinePlayMode.randomFive:
        return Icons.filter_5;
      case OnlinePlayMode.cinko:
        return Icons.grid_on;
      case OnlinePlayMode.loto:
        return Icons.grid_view;
      case OnlinePlayMode.clubManager:
        return Icons.emoji_events_rounded;
      case OnlinePlayMode.letterDuel:
        return Icons.spellcheck_rounded;
      case OnlinePlayMode.playerAuction:
        return Icons.sell_outlined;
    }
  }

  Color get color {
    switch (this) {
      case OnlinePlayMode.fakeClubDuel: return const Color(0xFFCCFF00);
      case OnlinePlayMode.mysteryDuel: return const Color(0xFF26C6DA);
      case OnlinePlayMode.careerRace: return const Color(0xFF26C6DA);
      case OnlinePlayMode.transferDuel: return const Color(0xFFCDDC39);
      case OnlinePlayMode.sharedXi:
        return const Color(0xFFFFB300);
      case OnlinePlayMode.clubCountry:
        return const Color(0xFF5C6BC0);
      case OnlinePlayMode.gridClassic:
        return const Color(0xFF66BB6A);
      case OnlinePlayMode.gridRandom:
        return const Color(0xFFAB47BC);
      case OnlinePlayMode.gridReverse:
        return const Color(0xFF26A69A);
      case OnlinePlayMode.randomFive:
        return const Color(0xFF42A5F5);
      case OnlinePlayMode.cinko:
        return const Color(0xFFEF5350);
      case OnlinePlayMode.loto:
        return const Color(0xFF26A69A);
      case OnlinePlayMode.clubManager:
        return const Color(0xFF00E676);
      case OnlinePlayMode.letterDuel:
        return const Color(0xFF33E6FF);
      case OnlinePlayMode.playerAuction:
        return const Color(0xFFFFB74D);
    }
  }

  /// Matchmaking / oda RTDB alanı için kısa kod.
  String get wireName {
    switch (this) {
      case OnlinePlayMode.fakeClubDuel: return 'fake_club_duel';
      case OnlinePlayMode.mysteryDuel: return 'mystery_duel';
      case OnlinePlayMode.careerRace: return 'career_race';
      case OnlinePlayMode.transferDuel: return 'transfer_duel';
      case OnlinePlayMode.sharedXi:
        return 'club_club';
      case OnlinePlayMode.clubCountry:
        return 'club_country';
      case OnlinePlayMode.gridClassic:
        return 'grid_classic';
      case OnlinePlayMode.gridRandom:
        return 'grid_random';
      case OnlinePlayMode.gridReverse:
        return 'grid_reverse';
      case OnlinePlayMode.randomFive:
        return 'random_five';
      case OnlinePlayMode.cinko:
        return 'cinko';
      case OnlinePlayMode.loto:
        return 'loto';
      case OnlinePlayMode.clubManager:
        return 'club_manager';
      case OnlinePlayMode.letterDuel:
        return 'letter_duel';
      case OnlinePlayMode.playerAuction:
        return 'player_auction';
    }
  }

  static OnlinePlayMode? fromWire(String? value) {
    switch (value) {
      case 'career_race': return OnlinePlayMode.careerRace;
      case 'fake_club_duel': return OnlinePlayMode.fakeClubDuel;
      case 'mystery_duel': return OnlinePlayMode.mysteryDuel;
      case 'transfer_duel': return OnlinePlayMode.transferDuel;
      case 'club_club':
      case 'shared_xi':
      case 'sharedXi':
        return OnlinePlayMode.sharedXi;
      case 'club_country':
      case 'clubCountry':
        return OnlinePlayMode.clubCountry;
      case 'grid_classic':
        return OnlinePlayMode.gridClassic;
      case 'grid_random':
        return OnlinePlayMode.gridRandom;
      case 'grid_reverse':
        return OnlinePlayMode.gridReverse;
      case 'random_five':
        return OnlinePlayMode.randomFive;
      case 'cinko':
        return OnlinePlayMode.cinko;
      case 'loto':
        return OnlinePlayMode.loto;
      case 'club_manager':
      case 'clubManager':
        return OnlinePlayMode.clubManager;
      case 'letter_duel':
      case 'letterDuel':
        return OnlinePlayMode.letterDuel;
      case 'player_auction':
      case 'playerAuction':
        return OnlinePlayMode.playerAuction;
      default:
        return null;
    }
  }

  GridSubType? get gridSubType {
    switch (this) {
      case OnlinePlayMode.gridClassic:
        return GridSubType.classic;
      case OnlinePlayMode.gridRandom:
        return GridSubType.random;
      case OnlinePlayMode.gridReverse:
        return GridSubType.reverse;
      default:
        return null;
    }
  }
}
