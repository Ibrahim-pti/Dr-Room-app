import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import '../providers/order_provider.dart';
import '../theme/app_colors.dart';
import '../utils/api_client.dart';
import '../../features/admin/admin_drivers_screen.dart';
import '../../features/admin/admin_orders_screen.dart';
import '../../features/admin/admin_tickets_screen.dart';
import '../../features/appointments/all_schedules_screen.dart';
import '../../features/driver/driver_dashboard_shell.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/orders/order_details_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/records/medical_records_screen.dart';
import '../../features/settings/patient_support_tickets_screen.dart';

enum NotificationTargetKind {
  orderDetails,
  ordersList,
  labResult,
  supportTicket,
  adminTicket,
  adminOrders,
  adminDrivers,
  driverOrders,
  appointment,
  detail,
}

class NotificationDestination {
  final NotificationTargetKind kind;
  final int? orderId;
  final String? serviceCategory;
  final int? ticketId;
  final String? ticketNumber;
  final Color color;
  final IconData icon;
  final bool hasDirectDestination;

  const NotificationDestination({
    required this.kind,
    this.orderId,
    this.serviceCategory,
    this.ticketId,
    this.ticketNumber,
    required this.color,
    required this.icon,
    this.hasDirectDestination = true,
  });

  String buttonLabel(String langCode) {
    final lang = langCode.toLowerCase();
    switch (kind) {
      case NotificationTargetKind.orderDetails:
      case NotificationTargetKind.ordersList:
        return switch (lang) {
          'en' => 'View Order',
          'ar' => 'عرض الطلب',
          'kmr' => 'داخوازنامێ ببینە',
          _ => 'بینینی داواکاری',
        };
      case NotificationTargetKind.labResult:
        return switch (lang) {
          'en' => 'View Results',
          'ar' => 'عرض النتائج',
          'kmr' => 'ئەنجامی ببینە',
          _ => 'بینینی ئەنجام',
        };
      case NotificationTargetKind.supportTicket:
      case NotificationTargetKind.adminTicket:
        return switch (lang) {
          'en' => 'Open Ticket',
          'ar' => 'فتح التذكرة',
          'kmr' => 'تیکێتێ ببینە',
          _ => 'بینینی تیکێت',
        };
      case NotificationTargetKind.adminOrders:
        return switch (lang) {
          'en' => 'View Orders',
          'ar' => 'عرض الطلبات',
          'kmr' => 'داخوازنامەیان ببینە',
          _ => 'بینینی داواکارییەکان',
        };
      case NotificationTargetKind.adminDrivers:
        return switch (lang) {
          'en' => 'Manage Drivers',
          'ar' => 'إدارة السائقين',
          'kmr' => 'شوفێران ببینە',
          _ => 'بینینی شۆفێرەکان',
        };
      case NotificationTargetKind.driverOrders:
        return switch (lang) {
          'en' => 'View Task',
          'ar' => 'عرض المهمة',
          'kmr' => 'ئەرکی ببینە',
          _ => 'بینینی ئەرک',
        };
      case NotificationTargetKind.appointment:
        return switch (lang) {
          'en' => 'View Appointments',
          'ar' => 'عرض المواعيد',
          'kmr' => 'چاڤپێکەڤتنان ببینە',
          _ => 'بینینی چاوپێکەوتن',
        };
      case NotificationTargetKind.detail:
        return switch (lang) {
          'en' => 'View Details',
          'ar' => 'عرض التفاصيل',
          'kmr' => 'هوورکاتیان ببینە',
          _ => 'بینینی وردەکاری',
        };
    }
  }
}

class NotificationRouter {
  NotificationRouter._();

  static Map<String, dynamic> _extractDataMap(Map<String, dynamic> raw) {
    final out = <String, dynamic>{};
    final nested = raw['data'];
    if (nested is Map) {
      nested.forEach((k, v) => out['$k'] = v);
    } else if (nested is String && nested.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(nested);
        if (decoded is Map) {
          decoded.forEach((k, v) => out['$k'] = v);
        }
      } catch (_) {}
    }

    for (final key in [
      'target',
      'order_id',
      'ticket_id',
      'ticket_number',
      'service_type',
      'category',
      'status',
      'type',
    ]) {
      if (raw[key] != null && '${raw[key]}'.trim().isNotEmpty && !out.containsKey(key)) {
        out[key] = raw[key];
      }
    }
    return out;
  }

  static String? _normalizeServiceCategory(String? rawService, String lowerHaystack) {
    final s = (rawService ?? '').toLowerCase();
    if (s.contains('nurs') ||
        lowerHaystack.contains('پەرستار') ||
        lowerHaystack.contains('تمريض') ||
        lowerHaystack.contains('nurs')) {
      return 'nursing';
    }
    if (s.contains('pharmac') ||
        s.contains('medic') ||
        lowerHaystack.contains('دەرمان') ||
        lowerHaystack.contains('صيدل') ||
        lowerHaystack.contains('دواء') ||
        lowerHaystack.contains('pharmac') ||
        lowerHaystack.contains('medic')) {
      return 'pharmacy';
    }
    if (s.contains('lab') ||
        lowerHaystack.contains('تاقیگە') ||
        lowerHaystack.contains('مختبر') ||
        lowerHaystack.contains('نموونە') ||
        lowerHaystack.contains('عينة') ||
        lowerHaystack.contains('lab')) {
      return 'lab';
    }
    return null;
  }

  static NotificationDestination resolve(
    Map<String, dynamic> raw, {
    String userRole = 'patient',
  }) {
    final role = userRole.toLowerCase().trim();
    final isAdminOrStaff = role == 'admin' || role == 'staff';
    final isDriver = role == 'driver';

    final data = _extractDataMap(raw);
    final type = '${raw['type'] ?? data['type'] ?? 'general'}'.toLowerCase().trim();
    final explicitTarget = '${data['target'] ?? ''}'.toLowerCase().trim();

    final haystack = [
      raw['title'],
      raw['title_en'],
      raw['title_ar'],
      raw['title_kmr'],
      raw['message'],
      raw['message_en'],
      raw['message_ar'],
      raw['message_kmr'],
    ].where((e) => e != null).map((e) => e.toString()).join(' ');
    final lower = haystack.toLowerCase();

    final ticketId = int.tryParse('${data['ticket_id'] ?? ''}');
    final tktMatch = RegExp(r'(TKT-[A-Z0-9-]+)', caseSensitive: false).firstMatch(haystack);
    final ticketNumber = (data['ticket_number']?.toString().trim().isNotEmpty == true)
        ? data['ticket_number'].toString().trim()
        : tktMatch?.group(1);

    int? orderId = int.tryParse('${data['order_id'] ?? ''}');
    if (orderId == null && ticketNumber == null) {
      final ordMatch = RegExp(r'#(\d+)').firstMatch(haystack);
      if (ordMatch != null) {
        orderId = int.tryParse(ordMatch.group(1) ?? '');
      }
    }

    final serviceCategory = _normalizeServiceCategory(
      data['service_type']?.toString() ?? data['category']?.toString(),
      lower,
    );

    // 1. Lab result ready -> Medical Records (Lab tab)
    final isLabResultSignal = explicitTarget == 'lab_result' ||
        explicitTarget == 'medical_records' ||
        type == 'lab_result' ||
        type == 'result' ||
        lower.contains('ئەنجامی پشکنین') ||
        lower.contains('lab test result') ||
        lower.contains('نتائج تحاليلك') ||
        lower.contains('نتيجة الفحص');
    if (isLabResultSignal && !isAdminOrStaff && !isDriver) {
      return NotificationDestination(
        kind: NotificationTargetKind.labResult,
        orderId: orderId,
        serviceCategory: 'lab',
        color: const Color(0xFF3B82F6),
        icon: Iconsax.document_text,
      );
    }

    // 2. Support tickets (Admin or Patient)
    final isTicketSignal = explicitTarget == 'admin_ticket' ||
        explicitTarget == 'support_ticket' ||
        type.startsWith('ticket') ||
        type.startsWith('support_ticket') ||
        ticketId != null ||
        ticketNumber != null ||
        lower.contains('تیکێت') ||
        lower.contains('التذكرة') ||
        lower.contains('ticket');
    if (isTicketSignal) {
      final adminTarget = explicitTarget == 'admin_ticket' ||
          type == 'ticket_message' ||
          type == 'support_ticket' ||
          isAdminOrStaff;
      return NotificationDestination(
        kind: adminTarget
            ? NotificationTargetKind.adminTicket
            : NotificationTargetKind.supportTicket,
        ticketId: ticketId,
        ticketNumber: ticketNumber,
        color: const Color(0xFFEC4899),
        icon: Iconsax.message_text,
      );
    }

    // 3. Admin drivers alert
    if (explicitTarget == 'admin_drivers' ||
        type == 'new_driver_application' ||
        lower.contains('تیمی پزیشکی گەڕۆک') ||
        lower.contains('داواکاری پەیوەندیکردن')) {
      return const NotificationDestination(
        kind: NotificationTargetKind.adminDrivers,
        color: Color(0xFF10B981),
        icon: Iconsax.truck,
      );
    }

    // 4. Driver tasks
    if (explicitTarget == 'driver_orders' ||
        explicitTarget == 'driver_dashboard' ||
        type == 'driver_offer' ||
        type == 'driver_assignment' ||
        type == 'driver_approved' ||
        type == 'driver_earnings_reset' ||
        type == 'nurse_pool_order' ||
        isDriver) {
      if (orderId != null ||
          type == 'driver_offer' ||
          type == 'driver_assignment' ||
          type == 'nurse_pool_order') {
        return NotificationDestination(
          kind: NotificationTargetKind.driverOrders,
          orderId: orderId,
          serviceCategory: serviceCategory,
          color: const Color(0xFFF59E0B),
          icon: Iconsax.truck,
        );
      }
    }

    // 5. Admin orders
    if (explicitTarget == 'admin_orders' ||
        type == 'admin_new_order' ||
        (isAdminOrStaff &&
            (orderId != null ||
                type.startsWith('order') ||
                lower.contains('داواکاری')))) {
      return NotificationDestination(
        kind: NotificationTargetKind.adminOrders,
        orderId: orderId,
        serviceCategory: serviceCategory,
        color: const Color(0xFFF59E0B),
        icon: Iconsax.box_1,
      );
    }

    // 6. Patient orders & deliveries
    final isOrderSignal = explicitTarget == 'order_details' ||
        explicitTarget == 'orders' ||
        type == 'order' ||
        type == 'order_update' ||
        type == 'order_status_update' ||
        type == 'order_created' ||
        type == 'delivery_status_update' ||
        orderId != null ||
        lower.contains('داواکاری') ||
        lower.contains('الطلب') ||
        lower.contains('طلبك') ||
        lower.contains('نموونە');
    if (isOrderSignal) {
      return NotificationDestination(
        kind: orderId != null
            ? NotificationTargetKind.orderDetails
            : NotificationTargetKind.ordersList,
        orderId: orderId,
        serviceCategory: serviceCategory,
        color: const Color(0xFFF59E0B),
        icon: Iconsax.box_1,
      );
    }

    // 7. Appointments / Calendar
    if (explicitTarget == 'appointment' ||
        type == 'calendar' ||
        type == 'appointment' ||
        lower.contains('چاوپێکەوتن') ||
        lower.contains('موعد') ||
        lower.contains('appointment')) {
      return const NotificationDestination(
        kind: NotificationTargetKind.appointment,
        color: Color(0xFF8B5CF6),
        icon: Iconsax.calendar_1,
      );
    }

    // 8. Fallback general / promo / system details sheet
    return NotificationDestination(
      kind: NotificationTargetKind.detail,
      color: type == 'promo'
          ? const Color(0xFFEC4899)
          : (type == 'system' || type == 'success')
              ? const Color(0xFF10B981)
              : const Color(0xFF3B82F6),
      icon: type == 'promo'
          ? Iconsax.ticket_discount
          : (type == 'system' || type == 'success')
              ? Iconsax.tick_circle
              : Iconsax.notification,
      hasDirectDestination: false,
    );
  }

  static Future<void> navigate(
    BuildContext context,
    Map<String, dynamic> raw, {
    String langCode = 'ckb',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('user_role') ?? 'patient';
    if (!context.mounted) return;

    final dest = resolve(raw, userRole: role);
    final nav = Navigator.of(context);

    switch (dest.kind) {
      case NotificationTargetKind.labResult:
        await nav.push(
          MaterialPageRoute(
            builder: (_) => const MedicalRecordsScreen(
              showBackButton: true,
              initialCategory: 'lab',
            ),
          ),
        );
        return;

      case NotificationTargetKind.supportTicket:
        await nav.push(
          MaterialPageRoute(
            builder: (_) => PatientSupportTicketsScreen(
              initialTicketId: dest.ticketId,
              initialTicketNumber: dest.ticketNumber,
            ),
          ),
        );
        return;

      case NotificationTargetKind.adminTicket:
        await nav.push(
          MaterialPageRoute(
            builder: (_) => AdminTicketsScreen(
              initialTicketId: dest.ticketId,
              initialTicketNumber: dest.ticketNumber,
            ),
          ),
        );
        return;

      case NotificationTargetKind.adminOrders:
        await nav.push(
          MaterialPageRoute(builder: (_) => const AdminOrdersScreen()),
        );
        return;

      case NotificationTargetKind.adminDrivers:
        await nav.push(
          MaterialPageRoute(builder: (_) => const AdminDriversScreen()),
        );
        return;

      case NotificationTargetKind.driverOrders:
        await nav.push(
          MaterialPageRoute(builder: (_) => const DriverDashboardShell()),
        );
        return;

      case NotificationTargetKind.appointment:
        await nav.push(
          MaterialPageRoute(builder: (_) => const AllSchedulesScreen()),
        );
        return;

      case NotificationTargetKind.orderDetails:
        if (dest.orderId != null) {
          final orderProvider = context.read<OrderProvider>();
          bool dialogOpen = true;
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const Center(child: CircularProgressIndicator()),
          ).then((_) => dialogOpen = false);

          OrderModel? order;
          try {
            order = await orderProvider.fetchOrderById('${dest.orderId}');
          } finally {
            if (dialogOpen && context.mounted) {
              Navigator.of(context, rootNavigator: true).pop();
            }
          }
          if (!context.mounted) return;

          if (order != null) {
            await nav.push(
              MaterialPageRoute(
                builder: (_) => OrderDetailsScreen(order: order!),
              ),
            );
            return;
          }
        }
        await nav.push(
          MaterialPageRoute(
            builder: (_) => OrdersScreen(fixedCategory: dest.serviceCategory),
          ),
        );
        return;

      case NotificationTargetKind.ordersList:
        await nav.push(
          MaterialPageRoute(
            builder: (_) => OrdersScreen(fixedCategory: dest.serviceCategory),
          ),
        );
        return;

      case NotificationTargetKind.detail:
        await showDetailSheet(context, raw, langCode: langCode);
        return;
    }
  }

  static Future<void> openFromPush(Map<String, dynamic> data) async {
    NavigatorState? nav = appNavigatorKey.currentState;
    if (nav == null) {
      await Future.delayed(const Duration(milliseconds: 500));
      nav = appNavigatorKey.currentState;
    }
    final ctx = nav?.context ?? appNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('user_role') ?? 'patient';
    if (!ctx.mounted) return;

    final dest = resolve(data, userRole: role);
    if (dest.hasDirectDestination) {
      await navigate(ctx, data);
    } else {
      await nav?.push(
        MaterialPageRoute(builder: (_) => const NotificationsScreen()),
      );
    }
  }

  static Future<void> showDetailSheet(
    BuildContext context,
    Map<String, dynamic> notif, {
    String langCode = 'ckb',
  }) async {
    String pick(String field) {
      final lang = langCode.toLowerCase();
      if (lang == 'en' && '${notif['${field}_en'] ?? ''}'.isNotEmpty) {
        return notif['${field}_en'].toString();
      }
      if (lang == 'ar' && '${notif['${field}_ar'] ?? ''}'.isNotEmpty) {
        return notif['${field}_ar'].toString();
      }
      if (lang == 'kmr' && '${notif['${field}_kmr'] ?? ''}'.isNotEmpty) {
        return notif['${field}_kmr'].toString();
      }
      return (notif[field] ?? '').toString();
    }

    final title = pick('title');
    final message = pick('message');
    final imagePath = notif['image_path']?.toString();
    final hasImage = imagePath != null && imagePath.trim().isNotEmpty;
    final date = notif['created_at'] != null
        ? notif['created_at'].toString().substring(0, 10)
        : '';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          decoration: BoxDecoration(
            color: AppColors.getSurface(ctx),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.getBorder(ctx),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Rabar',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppColors.getTextTitle(ctx),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (date.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    date,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ),
              if (hasImage) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    ApiClient.getImageUrl(imagePath),
                    width: double.infinity,
                    height: 190,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                message,
                style: TextStyle(
                  fontFamily: 'Rabar',
                  fontSize: 14,
                  height: 1.6,
                  color: AppColors.getTextSubtitle(ctx),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
