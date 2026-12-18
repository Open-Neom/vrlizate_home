import 'package:flutter_test/flutter_test.dart';
import 'package:vrlizate_home/vrlizate_home_spatial.dart';

void main() {
  const rooms = [
    ...VrHomeEcosystemRoom.defaults,
    VrHomeEcosystemRoom.famousMalls,
    VrHomeEcosystemRoom.openSourceGames,
    VrHomeEcosystemRoom.freeStreamingTv,
    VrHomeEcosystemRoom.rentableDomainShowcase,
    VrHomeEcosystemRoom.pdfReadingRoom,
  ];

  test(
    'VRilio welcomes visitors by brand and repeats only on the last tip',
    () {
      final es = VrHomePlazaTutorial.stepsFor('es');
      final en = VrHomePlazaTutorial.stepsFor('en');
      expect(es, same(VrHomePlazaTutorial.steps));
      expect(VrHomePlazaTutorial.stepsFor('es-MX'), same(es));
      expect(VrHomePlazaTutorial.stepsFor('fr'), same(es));
      expect(VrHomePlazaTutorial.stepsFor('EN_us'), same(en));
      expect(en.first, contains('your VRlizate guide'));
      expect(es.first, contains('tu guía de VRlizate'));
      for (final steps in [es, en]) {
        expect(steps, hasLength(6));
        expect(steps.first, contains('VRilio'));
        expect(steps.join(' '), contains('Pasar a VR'));
        for (final (index, line) in steps.indexed) {
          expect(line.length, lessThanOrEqualTo(168));
          expect(line, isNot(matches(RegExp(r'^\s*\d+\s*/\s*\d+'))));
          final last = index == steps.length - 1;
          expect(VrHomePlazaTutorial.isFinalStepText(' $line '), last);
          expect(
            VrHomePlazaTutorial.advanceActionLabel(line),
            last ? 'Repetir' : 'Siguiente',
          );
        }
      }
      expect(VrHomePlazaTutorial.isFinalStepText(null), isFalse);
      expect(VrHomePlazaTutorial.isFinalStepText('${en.last} more'), isFalse);
    },
  );

  test('all thirteen guides keep the action, panel and bubble in sync', () {
    expect(rooms, hasLength(13));
    for (final room in rooms) {
      final guide = VrHomeExperienceGuides.forRoom(room);
      final es = guide.steps;
      final en = VrHomeExperienceGuides.stepsFor(guide.visitorId, es, 'en-US');
      expect(en, isNot(equals(es)), reason: room.id);
      expect(en, hasLength(es.length));
      for (final line in en) {
        // HomePlazaCrowd truncates longer bubble copy.
        expect(line.length, inInclusiveRange(1, 168), reason: room.id);
      }
      for (final original in [es, en]) {
        for (final live in [es, en]) {
          expect(
            VrHomeExperienceGuides.advanceActionLabel(original, live.first),
            'Siguiente',
          );
          expect(
            VrHomeExperienceGuides.advancePanelLabel(original, live.last),
            'Repetir guía',
          );
          expect(
            VrHomeExperienceGuides.speakingBubbleHint(original, live.last),
            contains('A · Repetir'),
          );
        }
      }
      expect(
        VrHomeExperienceGuides.stepsFor(guide.visitorId, es, 'es'),
        same(es),
      );
    }
  });

  test('untranslated scripts keep their identity and their own final line', () {
    final guide = VrHomeExperienceGuides.forRoom(
      VrHomeEcosystemRoom.famousMalls,
    );
    final translate = VrHomeExperienceGuides.stepsFor;
    final isFinal = VrHomeExperienceGuides.isFinalStepText;
    final es = guide.steps;
    final en = translate(guide.visitorId, es.toList(), 'en');
    final custom = [es.first, 'Recorre mi mundo.'];
    final customId = VrHomeExperienceGuides.visitorIdForRoom('custom');
    expect(translate(customId, es, 'en'), same(es));
    expect(translate('famous_malls', es, 'en'), same(es));
    expect(translate(guide.visitorId, es, 'de'), same(es));
    expect(translate(guide.visitorId, custom, 'en'), same(custom));
    expect(isFinal(custom, custom.last), isTrue);
    expect(isFinal(custom, en.last), isFalse);
    expect(isFinal(es, VrHomePlazaTutorial.stepsFor('en').last), isFalse);
    expect(isFinal(es, '${en.last} more'), isFalse);
    expect(isFinal(es, null), isFalse);
    expect(isFinal(const [], en.last), isFalse);
  });
}
