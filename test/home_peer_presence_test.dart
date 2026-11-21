import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_avatar/vrlizate_avatar.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';

void main() {
  group('Multi-user ecosystem presence models & gaze resolution', () {
    test('VrHomeRemoteUserPresence converts cleanly to VrPeerAvatarSnapshot', () {
      final user = VrHomeRemoteUserPresence(
        peerId: 'usr_ana_42',
        displayName: 'Ana',
        ecosystemId: 'home_plaza',
        ecosystemLabel: 'Gran Plaza Central',
        zoneName: 'Rotonda Central',
        x: 3.5,
        y: 0.36,
        z: 36.0,
        yaw: 1.2,
        vx: 0.8,
        vz: -0.4,
        appearance: VrAvatarAppearance(
          style: VrAvatarStyle.explorer,
          accentColorArgb: 0xFF6EC4D4,
        ),
        updatedAtMs: 1795200000000,
        transportLabel: 'Wi-Fi local',
      );

      expect(user.distanceTo(0.5, 32.0), closeTo(5.0, 1e-6));
      expect(user.formattedDistance(0.5, 32.0), '5.0 m');
      expect(user.formattedDistance(3.5, 35.6), '< 1 m');

      final snap = user.toAvatarSnapshot(sequence: 17);
      expect(snap.peerId, 'usr_ana_42');
      expect(snap.x, 3.5);
      expect(snap.y, 0.36);
      expect(snap.z, 36.0);
      expect(snap.yaw, 1.2);
      expect(snap.vx, 0.8);
      expect(snap.vz, -0.4);
      expect(snap.sequence, 17);
      expect(snap.appearance.style, VrAvatarStyle.explorer);
    });

    test(
      'HomeWorldInteractionResolver prioritizes nearby remote user over distant portal room',
      () {
        final target = HomeWorldInteractionResolver.resolve(
          focusedRemoteUserId: 'usr_mateo',
          focusedRemoteUserName: 'Mateo',
          focusedRemoteUserZone: 'Rotonda Central',
          focusedRemoteUserDistance: 3.2,
          hitRoom: VrHomeEcosystemRoom.defaults.first,
          hitDistance: 9.5,
        );

        expect(target, isNotNull);
        expect(target!.kind, HomeInteractiveObjectKind.remoteUser);
        expect(target.remoteUserPeerId, 'usr_mateo');
        expect(target.primaryActionLabel, 'Saludar');
        expect(
          target.contextualPrompt,
          contains('Mateo · Rotonda Central (3.2 m)'),
        );
      },
    );
  });
}
