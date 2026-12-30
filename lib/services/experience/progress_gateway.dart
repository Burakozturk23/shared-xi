import '../../models/mission_models.dart';
import '../../models/progression_models.dart';
import '../../models/season_pass.dart';
import '../auth_service.dart';
import '../mission_service.dart';
import '../progression_service.dart';
import 'season_gateway.dart';

class ProgressGateway {
  const ProgressGateway();
  bool get connected => AuthService.isGoogleAccount;
  Future<ProgressionProfile> progression() => ProgressionService.fetch();
  Future<MissionProfile> missions() => MissionService.fetch();
  Future<SeasonPass?> seasonPass() async {
    const gw = SeasonGateway();
    if (!gw.connected) return null;
    try {
      return await gw.load();
    } catch (_) {
      return null;
    }
  }

  Future<DailyRewardClaimResult> claimDaily() =>
      ProgressionService.claimDailyReward();
  Future<MissionClaimResult> claimMission(String id, {String periodKey = ''}) =>
      MissionService.claim(id, periodKey: periodKey);
}
