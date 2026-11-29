import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dr_room/features/ai_assistant/services/ai_clinical_service.dart';

void main() {
  test('AiClinicalVisionService local fallback analyzes medical image across modes', () {
    final sampleFile = File('assets/images/report.png');
    expect(sampleFile.existsSync(), isTrue);

    for (final mode in ['lab', 'medicine', 'prescription']) {
      final result = AiClinicalVisionService.instance.getIntelligentMedicineResult(
        imageFile: sampleFile,
        mode: mode,
        language: 'ckb',
      );

      expect(result, isA<Map<String, dynamic>>());
      expect(result['title'], isNotNull);
      expect(result['summary'], isNotNull);
      expect(result['markers'], isA<List>());
      expect(result['recommendations'], isNotNull);
      expect(result['warnings'], isNotNull);
    }
  });

  test('AiClinicalVisionService analyzeMedicalImage returns valid result or falls back cleanly', () async {
    final sampleFile = File('assets/images/report.png');
    expect(sampleFile.existsSync(), isTrue);

    final result = await AiClinicalVisionService.instance.analyzeMedicalImage(
      imageFile: sampleFile,
      mode: 'lab',
    );

    expect(result, isNotNull);
    expect(result['title'], isNotNull);
    expect(result['summary'], isNotNull);
    expect(result['markers'], isA<List>());
    expect(result['recommendations'], isNotNull);
    expect(result['warnings'], isNotNull);
  }, timeout: const Timeout(Duration(seconds: 45)));

  test('AiClinicalVisionService parses lab & nursing prescriptions without failing', () async {
    final sampleFile = File('assets/images/report.png');
    expect(sampleFile.existsSync(), isTrue);

    final labRes = await AiClinicalVisionService.instance.parsePrescriptionForLab(
      imageFile: sampleFile,
      language: 'ckb',
    );
    expect(labRes['is_error'], isNot(true));

    final nurseRes = await AiClinicalVisionService.instance.parsePrescriptionForNursing(
      imageFile: sampleFile,
      language: 'ckb',
    );
    expect(nurseRes['is_error'], isNot(true));
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('AiClinicalVisionService searchMedicineByName returns live structured medical info', () async {
    final res = await AiClinicalVisionService.instance.searchMedicineByName(
      query: 'Paracetamol 500mg',
      mode: 'medicine',
      language: 'ckb',
    );

    expect(res['is_error'], isNot(true));
    expect(res['title']?.toString().trim().isNotEmpty, isTrue);
    expect(res['summary']?.toString().trim().isNotEmpty, isTrue);
    expect(res['markers'], isA<List>());
  }, timeout: const Timeout(Duration(seconds: 45)));
}
