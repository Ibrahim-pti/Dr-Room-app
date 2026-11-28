import 'package:dr_room/features/admin/services/activity_log_pdf_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> payload(int count) => {
        'logs': List.generate(count, (i) {
          final at = DateTime.utc(2026, 11, 28 - (i % 5), 8 + (i % 10), i % 60);
          return {
            'id': i + 1,
            'user_name': 'Admin User',
            'user_role': 'admin',
            'action': ['created', 'updated', 'deleted', 'hid_review'][i % 4],
            'subject_type': 'App\\Models\\Order',
            'subject_label': i % 3 == 0 ? 'AppNotification: داواکارییەکەت تەواوبوو 🎉' : 'Order #$i',
            'created_at': at.toIso8601String(),
          };
        }),
        'summary': {
          'total': count,
          'staff': 1,
          'by_action': {'created': 1, 'updated': 2, 'deleted': 3},
        },
        'filters': {'from': '2026-11-24', 'to': '2026-11-28', 'action': '', 'search': ''},
        'truncated': count > 300,
        'branding': {},
        'generated_at': '2026-11-28 21:00',
      };

  test('ActivityLogPdfService builds a valid multi-page PDF', () async {
    final doc = await ActivityLogPdfService.generate(payload(400));
    final bytes = await doc.save();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
  });

  test('ActivityLogPdfService handles an empty result', () async {
    final doc = await ActivityLogPdfService.generate(payload(0));
    final bytes = await doc.save();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
